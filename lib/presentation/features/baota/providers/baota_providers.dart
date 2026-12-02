import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/baota_client.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/storage/storage_service.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../../data/repositories_impl/baota_repository_impl.dart';
import '../../../../domain/repositories/baota_repository.dart';
import '../../settings/providers/app_settings_provider.dart';

/// 按服务器 id 构建宝塔仓库。
///
/// 每个仓库持有独立的 [BaotaClient]，面板地址 / API Key / 超时变更后
/// 由 `invalidate` 重建，避免旧凭据残留。
final baotaRepositoryProvider = FutureProvider.autoDispose
    .family<BaotaRepository, int>((ref, serverId) async {
      final storage = ref.watch(storageServiceProvider);
      final server = await storage.getServer(serverId);
      if (server == null) {
        throw StateError('服务器不存在: $serverId');
      }
      final apiKey = await storage.getApiKey(serverId) ?? '';
      if (apiKey.isEmpty) {
        throw const BaotaException(BaotaFailureKind.auth, '该服务器没有保存宝塔 API 密钥');
      }
      final settings = await ref.watch(appSettingsControllerProvider.future);
      final client = await createBaotaClient(
        host: server.host,
        port: server.port,
        apiKey: apiKey,
        isHttps: server.isHttps,
        requestTimeout: Duration(seconds: settings.requestTimeoutSeconds),
        allowInsecureConnections: server.allowInsecureConnections,
      );
      ref.onDispose(client.dispose);
      return BaotaRepositoryImpl(client, fallbackHostname: server.displayName);
    });

final baotaOverviewProvider = FutureProvider.autoDispose
    .family<BaotaOverview, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      // 宝塔没有公开的“读取主机名”接口，仓库已用服务器名称兜底。
      return repo.getOverview();
    });

final baotaSitesProvider = FutureProvider.autoDispose
    .family<List<BaotaSite>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listSites();
    });

final baotaDatabasesProvider = FutureProvider.autoDispose
    .family<List<BaotaDatabase>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listDatabases();
    });

/// 数据库服务是否可用；`null` 表示面板没有返回该信息。
///
/// 宝塔在 MySQL 未安装/未启动时也会返回空数据库列表，单看列表无法区分
/// “还没有建库”和“服务没跑”，这里用环境配置补充说明。
final baotaDatabaseServiceProvider = FutureProvider.autoDispose
    .family<bool?, int>((ref, serverId) async {
      try {
        final client = await ref.watch(baotaClientProvider(serverId).future);
        final config = await BaotaApi(client).getConcifInfo();
        final mysql = config['mysql'];
        if (mysql is! Map) return null;
        final setup = mysql['setup'] == true || mysql['setup'] == 1;
        final status = mysql['status'] == true || mysql['status'] == 1;
        return setup && status;
      } catch (_) {
        return null;
      }
    });

final baotaCronJobsProvider = FutureProvider.autoDispose
    .family<List<BaotaCronJob>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listCronJobs();
    });

final baotaDockerContainersProvider = FutureProvider.autoDispose
    .family<List<BaotaDockerContainer>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listDockerContainers();
    });

typedef BaotaFilesKey = ({int serverId, String path});

/// 宝塔文件列表。路径与服务器一起作为 family key，切换目录时各自缓存。
final baotaFilesProvider = FutureProvider.autoDispose
    .family<BaotaFileList, BaotaFilesKey>((ref, key) async {
      final repo = await ref.watch(
        baotaRepositoryProvider(key.serverId).future,
      );
      return repo.listFiles(key.path);
    });

/// Nginx 防火墙概览；未安装插件时为 `null`。
final baotaWafProvider = FutureProvider.autoDispose
    .family<BaotaWafOverview?, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.getWafOverview();
    });

/// WAF 入口是否展示：只在已安装并启用插件时出现。
final baotaWafAvailableProvider = FutureProvider.autoDispose
    .family<bool, int>((ref, serverId) async {
      final waf = await ref.watch(baotaWafProvider(serverId).future);
      return waf != null;
    });
