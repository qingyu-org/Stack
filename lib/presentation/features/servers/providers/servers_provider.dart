import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/localization/locale_controller.dart';
import '../../../../core/network/baota_client.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/network/dio_client_provider.dart';
import '../../../../core/storage/storage_service.dart';
import '../../../../core/widgets/ios_server_widget_bridge.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/api/dashboard_api.dart';
import '../../../../data/repositories_impl/baota_dashboard_repository_impl.dart';
import '../../../../data/repositories_impl/server_repository_impl.dart';
import '../../../../data/services/baota_probe_service.dart';
import '../../../../data/services/panel_probe_service.dart';
import '../../../../data/services/ssh/ssh_connection_manager.dart';
import '../../../../domain/entities/dashboard.dart';
import '../../../../domain/entities/panel_edition.dart';
import '../../../../domain/entities/panel_node.dart';
import '../../../../domain/entities/panel_probe_result.dart';
import '../../../../domain/entities/panel_type.dart';
import '../../../../domain/entities/server.dart';
import '../../../../domain/entities/server_connection_config.dart';
import '../../../../domain/repositories/server_repository.dart';
import '../../settings/providers/app_settings_provider.dart';
import 'node_selection_provider.dart';

part 'servers_provider.g.dart';

/// 面板列表状态。
///
/// 只负责持久化与展示，连通性测试通过 [DashboardApi.getOsInfo] 走真实 API，
/// 验证 MD5 鉴权链路是否通畅。
@riverpod
class ServersNotifier extends _$ServersNotifier {
  @override
  FutureOr<List<Server>> build() async {
    final storage = ref.watch(storageServiceProvider);
    final subscription = storage.serversChanged.listen((_) {
      ref.invalidateSelf();
    });
    ref.onDispose(subscription.cancel);

    final repo = ref.watch(serverRepositoryProvider);
    final servers = await repo.list();
    unawaited(_syncServerWidgetData(repo, servers));
    unawaited(_refreshBaotaEditionsOnce(storage, repo, servers));
    return servers;
  }

  /// 升级到支持企业版识别后，对已有宝塔服务器补做一次授权探测。
  ///
  /// 旧版本把企业版记录成基础版，单靠用户重新编辑服务器不会自动纠正。
  /// 这里用一次性的本地标记做迁移；探测全部失败时不写标记，下次启动重试。
  static bool _baotaEditionMigrationRunning = false;
  static bool _baotaEditionMigrationAttempted = false;

  Future<void> _refreshBaotaEditionsOnce(
    StorageService storage,
    ServerRepository repo,
    List<Server> servers,
  ) async {
    const markerKey = 'baotaEditionProbeVersion';
    const markerValue = '2';
    if (storage.getString(markerKey) == markerValue) return;
    if (_baotaEditionMigrationAttempted) return;
    _baotaEditionMigrationAttempted = true;
    if (_baotaEditionMigrationRunning) return;
    _baotaEditionMigrationRunning = true;
    var disposed = false;
    ref.onDispose(() => disposed = true);
    try {
      final targets = servers
          .where((server) => server.baotaEnabled && server.id > 0)
          .toList(growable: false);
      if (targets.isEmpty) {
        await storage.setString(markerKey, markerValue);
        return;
      }

      final settings = await ref.read(appSettingsControllerProvider.future);
      var attempted = 0;
      var succeeded = 0;
      var changed = false;
      for (final server in targets) {
        final apiKey = await storage.getPanelApiKey(
          server.id,
          PanelType.baota,
        );
        if (apiKey == null || apiKey.isEmpty) continue;
        attempted++;
        BaotaClient? client;
        try {
          client = await createBaotaProbeClient(
            host: server.host,
            port: server.baotaPort,
            apiKey: apiKey,
            isHttps: server.baotaIsHttps,
            requestTimeoutSeconds: settings.requestTimeoutSeconds,
            customHeaders: settings.customHeaders,
            allowInsecureConnections: server.baotaAllowInsecureConnections,
          );
          final probe = await BaotaProbeService.detect(BaotaApi(client));
          succeeded++;
          if (server.panelType == PanelType.baota) {
            if (probe.edition == PanelEdition.unknown &&
                server.panelEdition != PanelEdition.unknown) {
              continue;
            }
            if (probe.edition == server.panelEdition &&
                probe.panelVersion == server.panelVersion) {
              continue;
            }
            server
              ..isPro = probe.isPro
              ..nodes = probe.nodes
              ..proCheckedAt = DateTime.now()
              ..panelVersion = probe.panelVersion
              ..panelProductName = probe.panelProductName
              ..panelEdition = probe.edition;
          } else {
            if (probe.edition == PanelEdition.unknown &&
                server.baotaPanelEdition != PanelEdition.unknown) {
              continue;
            }
            if (probe.edition == server.baotaPanelEdition &&
                probe.panelVersion == server.baotaPanelVersion) {
              continue;
            }
            server
              ..baotaIsPro = probe.isPro
              ..baotaPanelVersion = probe.panelVersion
              ..baotaPanelEdition = probe.edition;
          }
          await repo.update(server);
          changed = true;
        } catch (_) {
          // 单个服务器不可达时保留旧数据，不影响其他服务器。
        } finally {
          client?.dispose();
        }
      }

      if (attempted == 0 || succeeded > 0) {
        await storage.setString(markerKey, markerValue);
      }
      if (changed && !disposed) {
        final current = state.valueOrNull;
        if (current != null) {
          state = AsyncValue.data(List<Server>.of(current));
        }
      }
    } catch (_) {
      // 授权迁移是尽力而为，失败不能影响服务器列表。
    } finally {
      _baotaEditionMigrationRunning = false;
    }
  }

  /// Probes authentication with candidate settings before adding a panel.
  ///
  /// 1Panel 同时探测专业版节点信息；宝塔走自己的签名客户端与版本探测。
  /// 探测失败不会让添加流程失败（连接本身失败除外）。
  Future<PanelProbeResult> testConnection({
    required String host,
    required int port,
    required String apiKey,
    PanelType panelType = PanelType.onePanel,
    bool isHttps = false,
    bool allowInsecureConnections = false,
    CancelToken? cancelToken,
  }) async {
    final settings = await ref.read(appSettingsControllerProvider.future);
    if (panelType == PanelType.baota) {
      final client = await createBaotaProbeClient(
        host: host,
        port: port,
        apiKey: apiKey,
        isHttps: isHttps,
        requestTimeoutSeconds: settings.requestTimeoutSeconds,
        customHeaders: settings.customHeaders,
        allowInsecureConnections: allowInsecureConnections,
      );
      try {
        return await BaotaProbeService.detect(BaotaApi(client));
      } finally {
        client.dispose();
      }
    }

    final client = await createProbeClient(
      host: host,
      port: port,
      apiKey: apiKey,
      isHttps: isHttps,
      requestTimeoutSeconds: settings.requestTimeoutSeconds,
      customHeaders: settings.customHeaders,
      allowInsecureConnections: allowInsecureConnections,
    );
    final probeFuture = PanelProbeService.detect(client);
    try {
      await DashboardApi(client).getOsInfo(cancelToken: cancelToken);
      return await probeFuture;
    } finally {
      client.dispose();
    }
  }

  Future<void> addServer({
    required String name,
    required String host,
    required int port,
    required String apiKey,
    PanelType panelType = PanelType.onePanel,
    bool isHttps = false,
    bool allowInsecureConnections = false,
    PanelProbeResult? probe,
  }) async {
    final repo = ref.read(serverRepositoryProvider);

    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await repo.add(
        name: name.isEmpty ? null : name,
        host: host,
        port: port,
        panelType: panelType,
        isHttps: isHttps,
        allowInsecureConnections: allowInsecureConnections,
        apiKey: apiKey,
        probe: probe,
      );
      final servers = await repo.list();
      unawaited(_syncServerWidgetData(repo, servers));
      return servers;
    });
  }

  /// 新增或更新一台启用了任意 1～3 种连接方式的服务器。
  ///
  /// 所有启用的连接方式都会先由调用方完成连通性测试，并在这里一起写入
  /// 服务器元数据与安全存储中的凭据。
  Future<int> saveServerWithConnections({
    required int? serverId,
    required ServerConnectionConfig config,
  }) async {
    final repo = ref.read(serverRepositoryProvider);
    final primaryType = config.onePanelEnabled
        ? PanelType.onePanel
        : (config.baotaEnabled ? PanelType.baota : PanelType.bareMetal);
    final primaryPort = switch (primaryType) {
      PanelType.onePanel => config.onePanelPort,
      PanelType.baota => config.baotaPort,
      PanelType.bareMetal => config.sshPort,
    };
    final primaryHttps = switch (primaryType) {
      PanelType.onePanel => config.onePanelIsHttps,
      PanelType.baota => config.baotaIsHttps,
      PanelType.bareMetal => false,
    };
    final primaryInsecure = switch (primaryType) {
      PanelType.onePanel => config.onePanelAllowInsecureConnections,
      PanelType.baota => config.baotaAllowInsecureConnections,
      PanelType.bareMetal => false,
    };

    List<PanelNode> oldNodes = const [];
    late Server server;
    PanelType? previousPrimaryType;
    var previousSshEnabled = false;
    if (serverId == null) {
      server = Server();
    } else {
      final existing = await repo.find(serverId);
      if (existing == null) {
        throw StateError(
          ref.read(appLocalizationsProvider).common_serverNotFound,
        );
      }
      oldNodes = [for (final node in existing.nodes) node];
      previousPrimaryType = existing.panelType;
      previousSshEnabled = existing.sshEnabled;
      server = existing;
    }

    server
      ..name = config.name.isEmpty ? null : config.name
      ..host = config.host
      ..panelType = primaryType
      ..port = primaryPort
      ..isHttps = primaryHttps
      ..allowInsecureConnections = primaryInsecure
      ..sshEnabled = config.sshEnabled
      ..sshPort = config.sshPort
      ..sshUsername = config.sshUsername
      ..sshAuthType = config.sshAuthType
      ..onePanelEnabled = config.onePanelEnabled
      ..onePanelPort = config.onePanelPort
      ..onePanelIsHttps = config.onePanelIsHttps
      ..onePanelAllowInsecureConnections =
          config.onePanelAllowInsecureConnections
      ..baotaEnabled = config.baotaEnabled
      ..baotaPort = config.baotaPort
      ..baotaIsHttps = config.baotaIsHttps
      ..baotaAllowInsecureConnections = config.baotaAllowInsecureConnections
      ..onePanelEditionOverride = config.onePanelEditionOverride
      ..baotaEditionOverride = config.baotaEditionOverride;
    server.editionOverride = switch (primaryType) {
      PanelType.onePanel => config.onePanelEditionOverride,
      PanelType.baota => config.baotaEditionOverride,
      PanelType.bareMetal => PanelEditionOverride.auto,
    };
    server.sshHostKey = config.sshEnabled ? config.sshHostKey : '';

    final now = DateTime.now();
    final onePanelProbe = config.onePanelProbe;
    if (onePanelProbe != null) {
      server
        ..onePanelPanelEdition = onePanelProbe.edition
        ..onePanelPanelVersion = onePanelProbe.panelVersion
        ..onePanelIsPro = onePanelProbe.isPro;
    }
    final baotaProbe = config.baotaProbe;
    if (baotaProbe != null) {
      server
        ..baotaPanelEdition = baotaProbe.edition
        ..baotaPanelVersion = baotaProbe.panelVersion
        ..baotaIsPro = baotaProbe.isPro;
    }

    if (primaryType == PanelType.onePanel) {
      if (onePanelProbe != null) {
        server
          ..isPro = onePanelProbe.isPro
          ..nodes = onePanelProbe.nodes
          ..proCheckedAt = now
          ..panelVersion = onePanelProbe.panelVersion
          ..panelProductName = onePanelProbe.panelProductName
          ..panelEdition = onePanelProbe.edition;
      } else if (serverId == null) {
        server
          ..isPro = false
          ..nodes = [PanelNode.local()]
          ..panelEdition = PanelEdition.community
          ..panelProductName = '1Panel';
      } else if (previousPrimaryType != PanelType.onePanel) {
        server
          ..isPro = server.onePanelIsPro
          ..nodes = [PanelNode.local()]
          ..panelVersion = server.onePanelPanelVersion
          ..panelProductName = '1Panel'
          ..panelEdition = server.onePanelPanelEdition;
      }
    } else if (primaryType == PanelType.baota) {
      if (baotaProbe != null) {
        server
          ..isPro = baotaProbe.isPro
          ..nodes = baotaProbe.nodes
          ..proCheckedAt = now
          ..panelVersion = baotaProbe.panelVersion
          ..panelProductName = baotaProbe.panelProductName
          ..panelEdition = baotaProbe.edition;
      } else if (serverId == null) {
        server
          ..isPro = false
          ..nodes = [PanelNode.local()]
          ..panelEdition = PanelEdition.basic
          ..panelProductName = '宝塔面板';
      } else if (previousPrimaryType != PanelType.baota) {
        server
          ..isPro = server.baotaIsPro
          ..nodes = [PanelNode.local()]
          ..panelVersion = server.baotaPanelVersion
          ..panelProductName = '宝塔面板'
          ..panelEdition = server.baotaPanelEdition;
      }
    }

    if (!config.onePanelEnabled) {
      server
        ..onePanelPanelEdition = PanelEdition.unknown
        ..onePanelPanelVersion = ''
        ..onePanelIsPro = false;
    }
    if (!config.baotaEnabled) {
      server
        ..baotaPanelEdition = PanelEdition.unknown
        ..baotaPanelVersion = ''
        ..baotaIsPro = false;
    }

    if (serverId == null) {
      server = await repo.addConfigured(
        server,
        sshCredentials: config.sshCredentials,
        onePanelApiKey: config.onePanelApiKey,
        baotaApiKey: config.baotaApiKey,
      );
    } else {
      await repo.update(server);
      if (config.sshEnabled) {
        if (config.sshCredentials != null) {
          await repo.saveSshCredentials(server.id, config.sshCredentials!);
        }
      } else {
        await repo.deleteSshCredentials(server.id);
      }
      if (config.onePanelEnabled) {
        if (config.onePanelApiKey.isNotEmpty) {
          await repo.savePanelApiKey(
            server.id,
            PanelType.onePanel,
            config.onePanelApiKey,
          );
        }
      } else {
        await repo.deletePanelApiKey(server.id, PanelType.onePanel);
      }
      if (config.baotaEnabled) {
        if (config.baotaApiKey.isNotEmpty) {
          await repo.savePanelApiKey(
            server.id,
            PanelType.baota,
            config.baotaApiKey,
          );
        }
      } else {
        await repo.deletePanelApiKey(server.id, PanelType.baota);
      }
    }

    _invalidateNodeClients(server.id, [...oldNodes, ...server.nodes]);
    ref.invalidate(activeNodeControllerProvider(server.id));
    if (config.sshEnabled || previousSshEnabled) {
      ref.read(sshConnectionManagerProvider).invalidate(server.id);
    }
    final servers = await repo.list();
    state = AsyncValue.data(servers);
    unawaited(_syncServerWidgetData(repo, servers));
    return server.id;
  }

  Future<void> removeServer(int id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(serverRepositoryProvider);
      final removed = await repo.find(id);
      _invalidateNodeClients(id, removed?.nodes ?? const []);
      ref.read(sshConnectionManagerProvider).invalidate(id);
      await repo.remove(id);
      final servers = await repo.list();
      unawaited(IosServerWidgetBridge.removeServer(id));
      unawaited(_syncServerWidgetData(repo, servers));
      return servers;
    });
  }

  Future<void> updateServer({
    required int id,
    required String name,
    required String host,
    required int port,
    required bool isHttps,
    required bool allowInsecureConnections,
    String? apiKey,
    PanelProbeResult? probe,
    PanelEditionOverride? editionOverride,
  }) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(serverRepositoryProvider);
      final server = await repo.find(id);
      if (server == null) {
        throw StateError(
          ref.read(appLocalizationsProvider).common_serverNotFound,
        );
      }
      final oldNodeNames = [for (final node in server.nodes) node.name];
      server
        ..name = name.isEmpty ? null : name
        ..host = host
        ..port = port
        ..isHttps = isHttps
        ..allowInsecureConnections = allowInsecureConnections;
      if (editionOverride != null) {
        server.editionOverride = editionOverride;
      }
      if (probe != null) {
        server
          ..isPro = probe.isPro
          ..nodes = probe.nodes
          ..proCheckedAt = DateTime.now()
          ..panelVersion = probe.panelVersion
          ..panelProductName = probe.panelProductName
          ..panelEdition = probe.edition;
      }
      await repo.update(
        server,
        apiKey: apiKey != null && apiKey.isNotEmpty ? apiKey : null,
      );
      _invalidateNodeClients(id, [
        for (final nodeName in oldNodeNames)
          PanelNode(id: nodeName, name: nodeName),
        ...server.nodes,
      ]);
      ref.invalidate(serverDashboardSnapshotProvider(id));
      ref.invalidate(activeNodeControllerProvider(id));
      final servers = await repo.list();
      unawaited(_syncServerWidgetData(repo, servers));
      return servers;
    });
  }

  Future<void> reorderServers(List<int> orderedIds) async {
    final repo = ref.read(serverRepositoryProvider);
    final current = state.valueOrNull;
    if (current != null) {
      final byId = {for (final server in current) server.id: server};
      state = AsyncValue.data([
        for (var i = 0; i < orderedIds.length; i++)
          if (byId[orderedIds[i]] case final server?) server..sortIndex = i,
      ]);
    }
    await repo.reorder(orderedIds);
    state = await AsyncValue.guard(() async {
      final servers = await repo.list();
      unawaited(_syncServerWidgetData(repo, servers));
      return servers;
    });
  }

  void _invalidateNodeClients(int serverId, Iterable<PanelNode> nodes) {
    // 已知节点直接失效；同时递增 revision，覆盖缓存里已不在当前拓扑中的
    // 旧节点，确保编辑面板后没有旧 API Key 的客户端残留。
    ref.read(nodeClientRevisionProvider(serverId).notifier).bump();
    final names = <String>{
      PanelNode.localName,
      for (final node in nodes) node.name,
    };
    for (final name in names) {
      ref.invalidate(nodeDioClientProvider(NodeClientKey(serverId, name)));
    }
    ref.invalidate(dioClientProvider(serverId));
    ref.invalidate(baotaClientProvider(serverId));
  }

  Future<void> _syncServerWidgetData(
    ServerRepository repo,
    List<Server> servers,
  ) async {
    final settings = await ref.read(appSettingsControllerProvider.future);
    final apiKeys = <int, String>{};
    for (final server in servers) {
      final apiKey = server.onePanelEnabled
          ? await repo.getApiKey(server.id)
          : (server.baotaEnabled
                ? await repo.getPanelApiKey(server.id, PanelType.baota)
                : null);
      if (apiKey != null && apiKey.isNotEmpty) {
        apiKeys[server.id] = apiKey;
      }
    }
    await IosServerWidgetBridge.syncServers(
      servers,
      apiKeys: apiKeys,
      requestTimeoutSeconds: settings.requestTimeoutSeconds,
      customHeaders: settings.customHeaders,
      appLocaleCode: ref
          .read(localeControllerProvider)
          .widgetLocaleCode(WidgetsBinding.instance.platformDispatcher.locale),
    );
  }
}

class ServerDashboardSnapshot {
  const ServerDashboardSnapshot({
    required this.dashboard,
    required this.fetchMs,
  });

  final Dashboard dashboard;
  final int fetchMs;
}

final serverDashboardSnapshotProvider = FutureProvider.autoDispose
    .family<ServerDashboardSnapshot, int>((ref, serverId) async {
      final server = await ref.read(serverRepositoryProvider).find(serverId);
      final stopWatch = Stopwatch()..start();
      final Dashboard dashboard;
      if (server != null &&
          server.baotaEnabled &&
          !server.onePanelEnabled) {
        final client = await ref.watch(baotaClientProvider(serverId).future);
        dashboard = await BaotaDashboardRepository(
          BaotaApi(client),
          host: server.host,
        ).getDashboard(ioOption: 'all', netOption: 'all');
      } else {
        final client = await ref.watch(dioClientProvider(serverId).future);
        dashboard = await DashboardApi(client).getDashboardSnapshot();
      }
      final snapshot = ServerDashboardSnapshot(
        dashboard: dashboard,
        fetchMs: stopWatch.elapsedMilliseconds,
      );
      if (server != null) {
        unawaited(
          IosServerWidgetBridge.upsertSnapshot(
            server: server,
            dashboard: dashboard,
            latencyMs: snapshot.fetchMs,
          ),
        );
      }
      return snapshot;
    });
