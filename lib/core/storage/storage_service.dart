import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/panel_node.dart';
import '../../domain/entities/panel_edition.dart';
import '../../domain/entities/panel_type.dart';
import '../../domain/entities/server.dart';
import '../../domain/entities/ssh_credentials.dart';
import '../platform/app_platform.dart';

import 'icloud_key_value_bridge.dart';
import 'webdav_sync_client.dart';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'storage_service.g.dart';

/// 同步提供 [StorageService] 的实例。
///
/// 必须在 main.dart 中完成初始化并通过 `ProviderScope.overrides` 覆盖此 Provider，
/// 否则任何读取都会抛出 [UnimplementedError]。
@Riverpod(keepAlive: true)
StorageService storageService(Ref ref) {
  throw UnimplementedError('storageServiceProvider 必须在 main.dart 中 override');
}

class StorageService {
  StorageService({ICloudKeyValueBridge? iCloudKeyValueBridge})
    : _iCloudKeyValueBridge = iCloudKeyValueBridge ?? ICloudKeyValueBridge();

  late final SharedPreferences _prefs;
  late final File _serversFile;
  final ICloudKeyValueBridge _iCloudKeyValueBridge;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  bool _secureStorageUnavailable = false;
  static const _secureFallbackPrefix = '__ohos_secure_fallback__';
  final StreamController<void> _serversChangedController =
      StreamController<void>.broadcast();
  final StreamController<void> _syncStatusController =
      StreamController<void>.broadcast();
  StreamSubscription<String>? _iCloudChangesSubscription;
  Future<void>? _cloudSyncInFlight;
  Future<void>? _webDavSyncInFlight;
  Future<void>? _serverSyncQueue;
  static const _legacyAllowInsecureConnectionsKey =
      'allow_insecure_connections';
  static const _serversFileName = 'servers.json';
  static const _serverSyncEnabledKey = 'server_sync_enabled';
  static const _serverSyncLastAttemptedAtKey = 'server_sync_last_attempted_at';
  static const _serverSyncLastSucceededAtKey = 'server_sync_last_succeeded_at';
  static const _serverSyncLastErrorKey = 'server_sync_last_error';
  static const _serverSyncPayloadKey = 'mono_dash_server_sync_payload_v1';
  static const _serverSyncTombstonesKey = 'server_sync_tombstones_v1';
  static const _webDavSyncEnabledKey = 'webdav_sync_enabled';
  static const _webDavSyncUrlKey = 'webdav_sync_url';
  static const _webDavSyncPathKey = 'webdav_sync_path';
  static const _webDavSyncUsernameKey = 'webdav_sync_username';
  static const _webDavSyncPasswordKey = 'webdav_sync_password';
  static const _webDavSyncApiKeysKey = 'webdav_sync_api_keys';
  static const _webDavSyncLastAttemptedAtKey = 'webdav_sync_last_attempted_at';
  static const _webDavSyncLastSucceededAtKey = 'webdav_sync_last_succeeded_at';
  static const _webDavSyncLastErrorKey = 'webdav_sync_last_error';
  static const _uuid = Uuid();
  static const _tombstoneRetention = Duration(days: 90);

  Stream<void> get serversChanged => _serversChangedController.stream;

  Stream<void> get syncStatusChanged => _syncStatusController.stream;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    Directory dir;
    try {
      dir = await getApplicationDocumentsDirectory();
    } catch (error) {
      if (!AppPlatform.isOhos) rethrow;
      debugPrint('Documents directory unavailable: $error');
      dir = Directory.systemTemp;
    }
    _serversFile = File('${dir.path}/$_serversFileName');
    await _migrateLegacyAllowInsecureConnections();
    await _normalizeStoredServers();
    _iCloudChangesSubscription = _iCloudKeyValueBridge.remoteChanges.listen((
      key,
    ) {
      if (key == _serverSyncPayloadKey) {
        unawaited(syncServersFromCloud());
      }
    });
  }

  Future<void> dispose() async {
    await _iCloudChangesSubscription?.cancel();
    await _serversChangedController.close();
    await _syncStatusController.close();
  }

  Future<void> _migrateLegacyAllowInsecureConnections() async {
    final legacyValue = _prefs.getBool(_legacyAllowInsecureConnectionsKey);
    if (legacyValue != true) return;

    final servers = await _readServers();
    for (final server in servers) {
      server.allowInsecureConnections = true;
      _touchServerSyncMetadata(server);
    }
    await _writeServers(servers, syncToCloud: false);
    await _prefs.remove(_legacyAllowInsecureConnectionsKey);
  }

  Future<void> _normalizeStoredServers() async {
    final servers = await _readServers();
    var changed = false;
    for (final server in servers) {
      changed = _ensureServerSyncMetadata(server) || changed;
    }
    await _migrateLegacyBaotaApiKeys(servers);
    if (await _mergeSameHostServers(servers)) {
      changed = true;
    }
    if (changed) {
      await _writeServers(servers, syncToCloud: false, notify: false);
    }
  }

  Future<void> _migrateLegacyBaotaApiKeys(List<Server> servers) async {
    for (final server in servers) {
      if (server.panelType != PanelType.baota ||
          !server.baotaEnabled ||
          server.onePanelEnabled) {
        continue;
      }
      final existing = await _secureRead(key: _baotaApiKeyKey(server.id));
      if (existing != null && existing.isNotEmpty) continue;
      final legacy = await _secureRead(key: _apiKeyKey(server.id));
      if (legacy == null || legacy.isEmpty) continue;
      await _secureWrite(key: _baotaApiKeyKey(server.id), value: legacy);
      await _secureDelete(key: _apiKeyKey(server.id));
    }
  }

  /// 把旧版本里同一台服务器拆成的多张记录合并成一条。
  ///
  /// 仅当两台记录的连接方式完全不重叠时才合并（例如一条 SSH + 一条宝塔），
  /// 同一主机上存在两个同类面板时保持原样，避免误合并不同实例。
  Future<bool> _mergeSameHostServers(List<Server> servers) async {
    final buckets = <String, List<Server>>{};
    for (final server in servers) {
      final key = server.host.trim().toLowerCase();
      if (key.isEmpty) continue;
      buckets.putIfAbsent(key, () => []).add(server);
    }
    final removed = <Server>[];
    for (final group in buckets.values) {
      if (group.length < 2) continue;
      group.sort((a, b) => a.sortIndex.compareTo(b.sortIndex));
      final merged = <Server>[];
      for (final server in group) {
        final types = server.enabledPanelTypes.toSet();
        if (types.isEmpty) {
          merged.add(server);
          continue;
        }
        Server? target;
        for (final candidate in merged) {
          final candidateTypes = candidate.enabledPanelTypes.toSet();
          if (candidateTypes.isNotEmpty &&
              candidateTypes.intersection(types).isEmpty) {
            target = candidate;
            break;
          }
        }
        if (target == null) {
          merged.add(server);
          continue;
        }
        await _mergeServerIntoSameHost(target, server);
        removed.add(server);
      }
    }
    if (removed.isEmpty) return false;
    servers.removeWhere((server) => removed.contains(server));
    for (var i = 0; i < servers.length; i++) {
      servers[i].sortIndex = i;
    }
    return true;
  }

  Future<void> _mergeServerIntoSameHost(Server target, Server source) async {
    // 先把目标记录的历史单协议字段实体化为显式多协议字段，避免修改
    // panelType 后旧字段的 fallback 语义发生变化。
    target
      ..sshEnabled = target.sshEnabled
      ..sshPort = target.sshPort
      ..onePanelEnabled = target.onePanelEnabled
      ..onePanelPort = target.onePanelPort
      ..onePanelIsHttps = target.onePanelIsHttps
      ..onePanelAllowInsecureConnections =
          target.onePanelAllowInsecureConnections
      ..baotaEnabled = target.baotaEnabled
      ..baotaPort = target.baotaPort
      ..baotaIsHttps = target.baotaIsHttps
      ..baotaAllowInsecureConnections = target.baotaAllowInsecureConnections;
    if (target.panelType == PanelType.onePanel) {
      target
        ..onePanelPanelEdition = target.panelEdition
        ..onePanelPanelVersion = target.panelVersion
        ..onePanelIsPro = target.isPro
        ..onePanelEditionOverride = target.editionOverride;
    } else if (target.panelType == PanelType.baota) {
      target
        ..baotaPanelEdition = target.panelEdition
        ..baotaPanelVersion = target.panelVersion
        ..baotaIsPro = target.isPro
        ..baotaEditionOverride = target.editionOverride;
    }
    if (target.name == null || target.name!.isEmpty) {
      target.name = source.name;
    }
    if (target.baotaEnabled && target.panelType == PanelType.baota) {
      final existingBaotaKey = await _secureRead(
        key: _baotaApiKeyKey(target.id),
      );
      if (existingBaotaKey == null || existingBaotaKey.isEmpty) {
        final legacyKey = await _secureRead(key: _apiKeyKey(target.id));
        if (legacyKey != null && legacyKey.isNotEmpty) {
          await _secureWrite(
            key: _baotaApiKeyKey(target.id),
            value: legacyKey,
          );
        }
      }
    }

    if (source.sshEnabled) {
      final credentials = await getSshCredentials(source.id);
      if (credentials != null) {
        await saveSshCredentials(target.id, credentials);
      }
      target
        ..sshEnabled = true
        ..sshPort = source.sshPort
        ..sshUsername = source.sshUsername
        ..sshAuthType = source.sshAuthType
        ..sshHostKey = source.sshHostKey;
      await deleteSshCredentials(source.id);
    }
    if (source.onePanelEnabled) {
      final key = await getPanelApiKey(source.id, PanelType.onePanel);
      if (key != null && key.isNotEmpty) {
        await _secureWrite(key: _apiKeyKey(target.id), value: key);
      }
      target
        ..onePanelEnabled = true
        ..onePanelPort = source.onePanelPort
        ..onePanelIsHttps = source.onePanelIsHttps
        ..onePanelAllowInsecureConnections =
            source.onePanelAllowInsecureConnections
        ..onePanelPanelEdition = _editionForSource(source, PanelType.onePanel)
        ..onePanelPanelVersion = source.panelType == PanelType.onePanel
            ? source.panelVersion
            : source.onePanelPanelVersion
        ..onePanelIsPro = source.panelType == PanelType.onePanel
            ? source.isPro
            : source.onePanelIsPro
        ..onePanelEditionOverride = source.onePanelEditionOverride;
      if (source.panelType == PanelType.onePanel &&
          source.nodes.isNotEmpty) {
        target.nodes = source.nodes;
      }
    }
    if (source.baotaEnabled) {
      final key = await getPanelApiKey(source.id, PanelType.baota);
      if (key != null && key.isNotEmpty) {
        await _secureWrite(key: _baotaApiKeyKey(target.id), value: key);
      }
      target
        ..baotaEnabled = true
        ..baotaPort = source.baotaPort
        ..baotaIsHttps = source.baotaIsHttps
        ..baotaAllowInsecureConnections =
            source.baotaAllowInsecureConnections
        ..baotaPanelEdition = _editionForSource(source, PanelType.baota)
        ..baotaPanelVersion = source.panelType == PanelType.baota
            ? source.panelVersion
            : source.baotaPanelVersion
        ..baotaIsPro = source.panelType == PanelType.baota
            ? source.isPro
            : source.baotaIsPro
        ..baotaEditionOverride = source.baotaEditionOverride;
    }
    await deleteSshCredentials(source.id);
    await _secureDelete(key: _apiKeyKey(source.id));
    await _secureDelete(key: _baotaApiKeyKey(source.id));

    final primaryType = target.primaryPanelType;
    target
      ..panelType = primaryType
      ..port = target.primaryPort
      ..isHttps = target.primaryIsHttps
      ..allowInsecureConnections = target.primaryAllowInsecureConnections;
    if (primaryType == PanelType.onePanel) {
      target
        ..isPro = target.onePanelIsPro
        ..panelVersion = target.onePanelPanelVersion
        ..panelProductName = '1Panel'
        ..panelEdition = _resolveMergedEdition(
          target.onePanelPanelEdition,
          target.onePanelEditionOverride,
          isBaota: false,
        )
        ..editionOverride = target.onePanelEditionOverride;
    } else if (primaryType == PanelType.baota) {
      target
        ..isPro = target.baotaIsPro
        ..panelVersion = target.baotaPanelVersion
        ..panelProductName = '宝塔面板'
        ..panelEdition = _resolveMergedEdition(
          target.baotaPanelEdition,
          target.baotaEditionOverride,
          isBaota: true,
        )
        ..editionOverride = target.baotaEditionOverride;
      if (target.nodes.isEmpty) target.nodes = [PanelNode.local()];
    }
    _touchServerSyncMetadata(target);
    await _recordServerTombstone(source.syncId);
  }

  PanelEdition _editionForSource(Server source, PanelType type) {
    if (source.panelType == type) return source.effectivePanelEdition;
    return type == PanelType.baota
        ? source.baotaPanelEdition
        : source.onePanelPanelEdition;
  }

  PanelEdition _resolveMergedEdition(
    PanelEdition stored,
    PanelEditionOverride override, {
    required bool isBaota,
  }) {
    return switch (override) {
      PanelEditionOverride.pro => PanelEdition.pro,
      PanelEditionOverride.enterprise =>
        isBaota ? PanelEdition.enterprise : PanelEdition.pro,
      PanelEditionOverride.community =>
        isBaota ? PanelEdition.basic : PanelEdition.community,
      PanelEditionOverride.auto =>
        stored != PanelEdition.unknown
            ? stored
            : (isBaota ? PanelEdition.basic : PanelEdition.community),
    };
  }

  // --- UI State (Shared Preferences) ---

  String? getString(String key) => _prefs.getString(key);

  Future<void> setString(String key, String value) async {
    await _prefs.setString(key, value);
  }

  Future<void> remove(String key) async {
    await _prefs.remove(key);
  }

  // --- Secure State (Keychain / Keystore) ---

  Future<String?> getSecureString(String key) => _secureRead(key: key);

  Future<void> setSecureString(String key, String value) =>
      _secureWrite(key: key, value: value);

  Future<void> removeSecureString(String key) => _secureDelete(key: key);

  /// OHOS may not ship a secure-storage plugin. Keep the app usable by falling
  /// back to SharedPreferences there; Android/iOS still surface real errors.
  Future<String?> _secureRead({required String key}) async {
    if (!_secureStorageUnavailable) {
      try {
        return await _secureStorage.read(key: key);
      } on MissingPluginException {
        _markSecureStorageUnavailable();
      } on PlatformException catch (error) {
        if (!AppPlatform.isOhos) rethrow;
        debugPrint('Secure storage unavailable: ${error.code}');
        _markSecureStorageUnavailable();
      }
    }
    return _prefs.getString('$_secureFallbackPrefix$key');
  }

  Future<void> _secureWrite({
    required String key,
    required String value,
  }) async {
    if (!_secureStorageUnavailable) {
      try {
        await _secureStorage.write(key: key, value: value);
        return;
      } on MissingPluginException {
        _markSecureStorageUnavailable();
      } on PlatformException catch (error) {
        if (!AppPlatform.isOhos) rethrow;
        debugPrint('Secure storage unavailable: ${error.code}');
        _markSecureStorageUnavailable();
      }
    }
    await _prefs.setString('$_secureFallbackPrefix$key', value);
  }

  Future<void> _secureDelete({required String key}) async {
    if (!_secureStorageUnavailable) {
      try {
        await _secureStorage.delete(key: key);
        return;
      } on MissingPluginException {
        _markSecureStorageUnavailable();
      } on PlatformException catch (error) {
        if (!AppPlatform.isOhos) rethrow;
        debugPrint('Secure storage unavailable: ${error.code}');
        _markSecureStorageUnavailable();
      }
    }
    await _prefs.remove('$_secureFallbackPrefix$key');
  }

  void _markSecureStorageUnavailable() {
    if (_secureStorageUnavailable) return;
    _secureStorageUnavailable = true;
    debugPrint(
      'Secure storage plugin unavailable; using SharedPreferences fallback. '
      'API keys are not encrypted on this platform.',
    );
  }

  // --- Servers (JSON) ---

  Future<List<Server>> getServers() async {
    final servers = await _readServers();
    servers.sort((a, b) => a.sortIndex.compareTo(b.sortIndex));
    return servers;
  }

  Future<Server?> getServer(int id) async {
    final servers = await _readServers();
    for (final server in servers) {
      if (server.id == id) return server;
    }
    return null;
  }

  Future<void> saveServer(Server server) async {
    final servers = await _readServers();
    if (server.id <= 0) {
      server.id = _nextServerId(servers);
    }
    _touchServerSyncMetadata(server);

    final index = servers.indexWhere((item) => item.id == server.id);
    if (index == -1) {
      servers.add(server);
    } else {
      servers[index] = server;
    }
    await _writeServers(servers);
  }

  Future<void> deleteServer(int id) async {
    final servers = await _readServers();
    Server? removedServer;
    for (final server in servers) {
      if (server.id == id) {
        removedServer = server;
        break;
      }
    }
    final nextServers = servers.where((server) => server.id != id).toList();
    if (nextServers.length == servers.length) return;

    if (removedServer != null) {
      _ensureServerSyncMetadata(removedServer);
      await _recordServerTombstone(removedServer.syncId);
    }
    await _writeServers(nextServers);
    if (removedServer != null) {
      await _deleteApiKeyForServer(removedServer);
    } else {
      await deleteApiKey(id, sync: false);
    }
    await deleteSshCredentials(id);
    await deleteActiveNodeName(id);
  }

  // --- Active node (Per panel, local UI state) ---

  String activeNodeName(int serverId) {
    return _prefs.getString(_activeNodeKey(serverId)) ?? PanelNode.localName;
  }

  Future<void> setActiveNodeName(int serverId, String nodeName) async {
    final name = nodeName.trim();
    if (name.isEmpty || name == PanelNode.localName) {
      await _prefs.remove(_activeNodeKey(serverId));
      return;
    }
    await _prefs.setString(_activeNodeKey(serverId), name);
  }

  Future<void> deleteActiveNodeName(int serverId) async {
    await _prefs.remove(_activeNodeKey(serverId));
  }

  String _activeNodeKey(int serverId) => 'active_node_v1_$serverId';

  bool get isServerSyncEnabled =>
      _prefs.getBool(_serverSyncEnabledKey) ?? false;

  bool get isWebDavSyncEnabled =>
      _prefs.getBool(_webDavSyncEnabledKey) ?? false;

  Future<ServerSyncStatus> getServerSyncStatus() async {
    final enabled = isServerSyncEnabled;
    return ServerSyncStatus(
      enabled: enabled,
      iCloudAvailable: enabled
          ? (await _tryCloudOperation(_iCloudKeyValueBridge.isAvailable) ??
                false)
          : false,
      lastAttemptedAt: _dateTimeFromPrefs(_serverSyncLastAttemptedAtKey),
      lastSucceededAt: _dateTimeFromPrefs(_serverSyncLastSucceededAtKey),
      lastError: _prefs.getString(_serverSyncLastErrorKey),
    );
  }

  Future<WebDavSyncStatus> getWebDavSyncStatus() async {
    final config = await getWebDavSyncConfig();
    return WebDavSyncStatus(
      enabled: config.enabled,
      configured: config.isConfigured,
      url: config.url,
      lastAttemptedAt: _dateTimeFromPrefs(_webDavSyncLastAttemptedAtKey),
      lastSucceededAt: _dateTimeFromPrefs(_webDavSyncLastSucceededAtKey),
      lastError: _prefs.getString(_webDavSyncLastErrorKey),
    );
  }

  Future<void> setServerSyncEnabled(bool enabled) async {
    await _prefs.setBool(_serverSyncEnabledKey, enabled);
    _syncStatusController.add(null);
    if (!enabled) return;

    await _tryCloudOperation(_iCloudKeyValueBridge.start);
    await _normalizeStoredServers();
    await syncServersFromCloud(force: true);
  }

  Future<WebDavSyncConfig> getWebDavSyncConfig() async {
    final storedUrl = _prefs.getString(_webDavSyncUrlKey) ?? '';
    var url = storedUrl;
    var path = _prefs.getString(_webDavSyncPathKey);
    if (path == null && storedUrl.isNotEmpty) {
      // Keep existing sync files in place when upgrading from URL-only config.
      final uri = Uri.tryParse(storedUrl);
      if (uri != null &&
          uri.pathSegments.isNotEmpty &&
          uri.pathSegments.last.endsWith('.json')) {
        path = '/${uri.pathSegments.last}';
        url = uri
            .replace(pathSegments: uri.pathSegments.toList()..removeLast())
            .toString();
      } else if (uri?.host.toLowerCase() == 'dav.jianguoyun.com' &&
          (uri?.path == '/dav' || uri?.path == '/dav/')) {
        path = WebDavSyncClient.defaultPath;
      } else {
        path = '/${WebDavSyncClient.payloadFileName}';
      }
    }
    return WebDavSyncConfig(
      enabled: isWebDavSyncEnabled,
      url: url,
      path: path ?? WebDavSyncClient.defaultPath,
      username: _prefs.getString(_webDavSyncUsernameKey) ?? '',
      password: await _secureRead(key: _webDavSyncPasswordKey) ?? '',
      syncApiKeys: _prefs.getBool(_webDavSyncApiKeysKey) ?? false,
    );
  }

  Future<void> saveWebDavSyncConfig({
    required String url,
    required String path,
    required String username,
    required String password,
    required bool syncApiKeys,
  }) async {
    final previousConfig = await getWebDavSyncConfig();
    await _prefs.setString(_webDavSyncUrlKey, url.trim());
    await _prefs.setString(_webDavSyncPathKey, path.trim());
    await _prefs.setString(_webDavSyncUsernameKey, username.trim());
    await _prefs.setBool(_webDavSyncApiKeysKey, syncApiKeys);
    if (password.isEmpty) {
      await _secureDelete(key: _webDavSyncPasswordKey);
    } else {
      await _secureWrite(key: _webDavSyncPasswordKey, value: password);
    }
    _syncStatusController.add(null);

    if (previousConfig.enabled &&
        previousConfig.isConfigured &&
        previousConfig.syncApiKeys &&
        !syncApiKeys) {
      final sanitizedConfig = WebDavSyncConfig(
        enabled: previousConfig.enabled,
        url: previousConfig.url,
        path: previousConfig.path,
        username: previousConfig.username,
        password: previousConfig.password,
        syncApiKeys: false,
      );
      await _runServerSyncExclusive(
        () => _pushWebDavServerSyncSnapshot(sanitizedConfig),
      );
    } else if (syncApiKeys) {
      await _pushWebDavApiKeySnapshotIfNeeded();
    }
  }

  Future<void> setWebDavSyncEnabled(bool enabled) async {
    await _prefs.setBool(_webDavSyncEnabledKey, enabled);
    _syncStatusController.add(null);
    if (!enabled) return;

    await syncServersFromWebDav(force: true);
  }

  Future<void> syncServersFromCloud({bool force = false}) {
    if (!force && !isServerSyncEnabled) return Future.value();
    final inFlight = _cloudSyncInFlight;
    if (inFlight != null) return inFlight;

    late final Future<void> syncFuture;
    syncFuture = _runServerSyncExclusive(_syncServersFromCloud).whenComplete(
      () {
        if (identical(_cloudSyncInFlight, syncFuture)) {
          _cloudSyncInFlight = null;
        }
      },
    );
    _cloudSyncInFlight = syncFuture;
    return _cloudSyncInFlight!;
  }

  Future<void> syncServersFromWebDav({bool force = false}) {
    if (!force && !isWebDavSyncEnabled) return Future.value();
    final inFlight = _webDavSyncInFlight;
    if (inFlight != null) return inFlight;

    late final Future<void> syncFuture;
    syncFuture = _runServerSyncExclusive(_syncServersFromWebDav).whenComplete(
      () {
        if (identical(_webDavSyncInFlight, syncFuture)) {
          _webDavSyncInFlight = null;
        }
      },
    );
    _webDavSyncInFlight = syncFuture;
    return _webDavSyncInFlight!;
  }

  Future<void> _runServerSyncExclusive(Future<void> Function() operation) {
    final previous = _serverSyncQueue;
    late final Future<void> queued;
    queued = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // A failed sync should not block later sync attempts.
        }
      }
      await operation();
    }();

    late final Future<void> tracked;
    tracked = queued.whenComplete(() {
      if (identical(_serverSyncQueue, tracked)) {
        _serverSyncQueue = null;
      }
    });
    _serverSyncQueue = tracked;
    return tracked;
  }

  Future<void> _syncServersFromCloud() async {
    if (!isServerSyncEnabled) return;
    await _tryCloudOperation(_iCloudKeyValueBridge.start);
    await _normalizeStoredServers();
    await _markSyncAttempt();

    final isAvailable = await _tryCloudOperation(
      _iCloudKeyValueBridge.isAvailable,
    );
    if (isAvailable != true) {
      await _markSyncFailure('icloud_unavailable');
      return;
    }

    final remotePayloadString = await _tryCloudOperation(
      () => _iCloudKeyValueBridge.getString(_serverSyncPayloadKey),
    );
    final remotePayload = _ServerSyncPayload.tryDecode(remotePayloadString);
    if (remotePayload == null) {
      await _pushServerSyncSnapshot();
      await _markSyncSuccess();
      return;
    }

    final localServers = await _readServers();
    final localTombstones = _readServerTombstones();
    final mergeResult = _mergeServerSyncPayload(
      localServers: localServers,
      localTombstones: localTombstones,
      remotePayload: remotePayload,
    );

    if (mergeResult.changedLocalServers) {
      await _writeServers(
        mergeResult.servers,
        syncToCloud: false,
        notify: true,
      );
      for (final id in mergeResult.removedLocalServerIds) {
        final removedServer = _serverById(localServers, id);
        if (removedServer != null) {
          await _deleteApiKeyForServer(removedServer);
        } else {
          await deleteApiKey(id, sync: false);
        }
        await deleteSshCredentials(id);
      }
    }
    if (mergeResult.changedLocalTombstones) {
      await _writeServerTombstones(mergeResult.tombstones);
    }
    await _applyApiKeysFromPayload(remotePayload, mergeResult.servers);
    final nextPayload = await _buildServerSyncPayload(includeApiKeys: true);
    if (nextPayload.canonicalJson != remotePayload.canonicalJson) {
      await _tryCloudOperation(
        () => _iCloudKeyValueBridge.setString(
          _serverSyncPayloadKey,
          nextPayload.canonicalJson,
        ),
      );
    }
    await _markSyncSuccess();
  }

  Future<void> _syncServersFromWebDav() async {
    if (!isWebDavSyncEnabled) return;
    await _markWebDavSyncAttempt();

    final config = await getWebDavSyncConfig();
    if (!config.isConfigured) {
      await _markWebDavSyncFailure('webdav_unconfigured');
      return;
    }

    try {
      final client = WebDavSyncClient(
        url: config.url,
        path: config.path,
        username: config.username,
        password: config.password,
      );

      final remotePayloadString = await client.readPayload();
      final remotePayload = _ServerSyncPayload.tryDecode(remotePayloadString);
      if (remotePayload == null) {
        final localPayload = await _buildServerSyncPayload(
          includeApiKeys: config.syncApiKeys,
        );
        await client.writePayload(localPayload.canonicalJson);
        await _markWebDavSyncSuccess();
        return;
      }

      final localServers = await _readServers();
      final localTombstones = _readServerTombstones();
      final mergeResult = _mergeServerSyncPayload(
        localServers: localServers,
        localTombstones: localTombstones,
        remotePayload: remotePayload,
      );

      if (mergeResult.changedLocalServers) {
        await _writeServers(
          mergeResult.servers,
          syncToCloud: false,
          notify: true,
        );
        for (final id in mergeResult.removedLocalServerIds) {
          final removedServer = _serverById(localServers, id);
          if (removedServer != null) {
            await _deleteApiKeyForServer(removedServer);
          } else {
            await deleteApiKey(id, sync: false);
          }
          await deleteSshCredentials(id);
        }
      }
      if (mergeResult.changedLocalTombstones) {
        await _writeServerTombstones(mergeResult.tombstones);
      }
      if (config.syncApiKeys) {
        await _applyApiKeysFromPayload(remotePayload, mergeResult.servers);
      }

      final nextPayload = await _buildServerSyncPayload(
        includeApiKeys: config.syncApiKeys,
      );
      if (nextPayload.canonicalJson != remotePayload.canonicalJson) {
        await client.writePayload(nextPayload.canonicalJson);
      }
      await _markWebDavSyncSuccess();
    } catch (error) {
      await _markWebDavSyncFailure(_webDavSyncErrorCode(error));
    }
  }

  Future<List<Server>> _readServers() async {
    if (!await _serversFile.exists()) return [];

    final content = await _serversFile.readAsString();
    if (content.trim().isEmpty) return [];

    final json = jsonDecode(content);
    if (json is! List) return [];

    return json
        .whereType<Map>()
        .map((item) => Server.fromJson(Map<String, Object?>.from(item)))
        .toList();
  }

  Future<void> _writeServers(
    List<Server> servers, {
    bool syncToCloud = true,
    bool notify = false,
  }) async {
    if (!await _serversFile.parent.exists()) {
      await _serversFile.parent.create(recursive: true);
    }

    final content = const JsonEncoder.withIndent(
      '  ',
    ).convert(servers.map((server) => server.toJson()).toList());

    final tmpFile = File('${_serversFile.path}.tmp');
    await tmpFile.writeAsString('$content\n', flush: true);
    await tmpFile.rename(_serversFile.path);
    if (notify) {
      _serversChangedController.add(null);
    }
    if (syncToCloud) {
      await _pushServerSyncSnapshot();
    }
  }

  int _nextServerId(List<Server> servers) {
    var maxId = 0;
    for (final server in servers) {
      if (server.id > maxId) maxId = server.id;
    }
    return maxId + 1;
  }

  // --- API Keys (Secure Storage) ---

  String _apiKeyKey(int id) => 'api_key_$id';
  String _baotaApiKeyKey(int id) => 'baota_api_key_$id';

  Future<void> saveApiKey(int id, String apiKey) async {
    await _secureWrite(key: _apiKeyKey(id), value: apiKey);
    await _pushServerSyncSnapshot();
  }

  Future<String?> getApiKey(int id) => _secureRead(key: _apiKeyKey(id));

  /// 按连接方式读取 API Key。
  ///
  /// 1Panel 继续使用历史 `api_key_$id` 槽位；宝塔使用独立槽位，避免同一台
  /// 服务器同时启用两个面板时互相覆盖。旧版本只保存了单一面板密钥的宝塔
  /// 服务器仍从历史槽位兜底读取。
  Future<String?> getPanelApiKey(int id, PanelType panelType) async {
    if (panelType == PanelType.baota) {
      final key = await _secureRead(key: _baotaApiKeyKey(id));
      if (key != null && key.isNotEmpty) return key;
      final server = await getServer(id);
      if (server != null && !server.onePanelEnabled) {
        return _secureRead(key: _apiKeyKey(id));
      }
      return key;
    }
    return _secureRead(key: _apiKeyKey(id));
  }

  Future<void> savePanelApiKey(
    int id,
    PanelType panelType,
    String apiKey,
  ) async {
    final key = panelType == PanelType.baota
        ? _baotaApiKeyKey(id)
        : _apiKeyKey(id);
    await _secureWrite(key: key, value: apiKey);
    await _pushServerSyncSnapshot();
  }

  Future<void> deletePanelApiKey(int id, PanelType panelType) async {
    final key = panelType == PanelType.baota
        ? _baotaApiKeyKey(id)
        : _apiKeyKey(id);
    await _secureDelete(key: key);
    await _pushServerSyncSnapshot();
  }

  // --- SSH credentials (local secure storage only) ---

  String _sshCredentialsKey(int id) => 'ssh_credentials_$id';

  Future<SshCredentials?> getSshCredentials(int id) async {
    final raw = await _secureRead(key: _sshCredentialsKey(id));
    if (raw == null || raw.isEmpty) return null;
    return SshCredentials.fromJsonString(raw);
  }

  Future<void> saveSshCredentials(int id, SshCredentials credentials) async {
    await _secureWrite(
      key: _sshCredentialsKey(id),
      value: credentials.toJsonString(),
    );
  }

  Future<void> deleteSshCredentials(int id) async {
    await _secureDelete(key: _sshCredentialsKey(id));
  }

  Future<void> deleteApiKey(int id, {bool sync = true}) async {
    final server = await getServer(id);
    if (server != null) {
      await _deleteApiKeyForServer(server);
      if (sync) {
        await _pushServerSyncSnapshot();
      }
      return;
    }
    await _secureDelete(key: _apiKeyKey(id));
    if (sync) {
      await _pushServerSyncSnapshot();
    }
  }

  Future<void> _deleteApiKeyForServer(Server server) async {
    await _secureDelete(key: _apiKeyKey(server.id));
    await _secureDelete(key: _baotaApiKeyKey(server.id));
  }

  bool _ensureServerSyncMetadata(Server server) {
    var changed = false;
    if (server.syncId.trim().isEmpty) {
      server.syncId = _uuid.v4();
      changed = true;
    }
    if (server.createdAt == null) {
      server.createdAt = DateTime.now().toUtc();
      changed = true;
    }
    if (server.updatedAt == null) {
      server.updatedAt = server.createdAt ?? DateTime.now().toUtc();
      changed = true;
    }
    return changed;
  }

  void _touchServerSyncMetadata(Server server) {
    _ensureServerSyncMetadata(server);
    server.updatedAt = DateTime.now().toUtc();
  }

  Future<void> _recordServerTombstone(String syncId) async {
    if (syncId.isEmpty) return;
    final tombstones = _readServerTombstones();
    tombstones[syncId] = DateTime.now().toUtc();
    await _writeServerTombstones(tombstones);
  }

  Map<String, DateTime> _readServerTombstones() {
    final content = _prefs.getString(_serverSyncTombstonesKey);
    if (content == null || content.trim().isEmpty) return {};

    final decoded = jsonDecode(content);
    if (decoded is! Map) return {};

    final tombstones = <String, DateTime>{};
    for (final entry in decoded.entries) {
      final deletedAt = entry.value is String
          ? DateTime.tryParse(entry.value as String)
          : null;
      if (deletedAt != null) {
        tombstones[entry.key.toString()] = deletedAt;
      }
    }
    return tombstones;
  }

  Future<void> _writeServerTombstones(Map<String, DateTime> tombstones) async {
    final pruned = _pruneTombstones(tombstones);
    final content = jsonEncode(
      pruned.map((key, value) => MapEntry(key, value.toIso8601String())),
    );
    await _prefs.setString(_serverSyncTombstonesKey, content);
  }

  Map<String, DateTime> _pruneTombstones(Map<String, DateTime> tombstones) {
    final cutoff = DateTime.now().toUtc().subtract(_tombstoneRetention);
    return {
      for (final entry in tombstones.entries)
        if (entry.value.isAfter(cutoff)) entry.key: entry.value,
    };
  }

  Future<void> _pushServerSyncSnapshot() async {
    if (!isServerSyncEnabled && !isWebDavSyncEnabled) return;

    final payload = await _buildServerSyncPayload();
    if (isServerSyncEnabled) {
      final isAvailable = await _tryCloudOperation(
        _iCloudKeyValueBridge.isAvailable,
      );
      if (isAvailable == true) {
        final cloudPayload = await _buildServerSyncPayload(
          includeApiKeys: true,
        );
        await _tryCloudOperation(
          () => _iCloudKeyValueBridge.setString(
            _serverSyncPayloadKey,
            cloudPayload.canonicalJson,
          ),
        );
      }
    }
    if (isWebDavSyncEnabled) {
      final config = await getWebDavSyncConfig();
      await _pushWebDavServerSyncSnapshot(config, defaultPayload: payload);
    }
  }

  Future<void> _pushWebDavApiKeySnapshotIfNeeded() async {
    if (!isWebDavSyncEnabled) return;

    await _runServerSyncExclusive(() async {
      final config = await getWebDavSyncConfig();
      if (!config.isConfigured || !config.syncApiKeys) return;
      await _pushWebDavServerSyncSnapshot(config, markSuccess: true);
    });
  }

  Future<void> _pushWebDavServerSyncSnapshot(
    WebDavSyncConfig config, {
    _ServerSyncPayload? defaultPayload,
    bool markSuccess = false,
  }) async {
    if (!config.isConfigured) return;

    final client = WebDavSyncClient(
      url: config.url,
      path: config.path,
      username: config.username,
      password: config.password,
    );
    final webDavPayload = config.syncApiKeys
        ? await _buildServerSyncPayload(includeApiKeys: true)
        : defaultPayload ?? await _buildServerSyncPayload();
    try {
      await client.writePayload(webDavPayload.canonicalJson);
      if (markSuccess) {
        await _markWebDavSyncSuccess();
      }
    } catch (error) {
      await _markWebDavSyncFailure(_webDavSyncErrorCode(error));
    }
  }

  Future<_ServerSyncPayload> _buildServerSyncPayload({
    bool includeApiKeys = false,
  }) async {
    final servers = await _readServers();
    for (final server in servers) {
      _ensureServerSyncMetadata(server);
    }
    servers.sort((a, b) => a.sortIndex.compareTo(b.sortIndex));
    final tombstones = _pruneTombstones(_readServerTombstones());
    final apiKeys = <String, String>{};
    if (includeApiKeys) {
      for (final server in servers) {
        final apiKey = server.onePanelEnabled
            ? await getApiKey(server.id)
            : (server.baotaEnabled
                  ? await getPanelApiKey(server.id, PanelType.baota)
                  : null);
        if (apiKey != null && apiKey.isNotEmpty) {
          apiKeys[server.syncId] = apiKey;
        }
      }
    }
    return _ServerSyncPayload(
      updatedAt: _payloadUpdatedAt(servers, tombstones),
      servers: servers,
      tombstones: tombstones,
      apiKeys: apiKeys,
    );
  }

  Future<void> _applyApiKeysFromPayload(
    _ServerSyncPayload payload,
    List<Server> servers,
  ) async {
    if (payload.apiKeys.isEmpty) return;
    final serversBySyncId = {
      for (final server in servers) server.syncId: server,
    };
    for (final entry in payload.apiKeys.entries) {
      final server = serversBySyncId[entry.key];
      final apiKey = entry.value;
      if (server == null || apiKey.isEmpty) continue;
      final targetKey = !server.onePanelEnabled && server.baotaEnabled
          ? _baotaApiKeyKey(server.id)
          : _apiKeyKey(server.id);
      await _secureWrite(key: targetKey, value: apiKey);
    }
  }

  _ServerSyncMergeResult _mergeServerSyncPayload({
    required List<Server> localServers,
    required Map<String, DateTime> localTombstones,
    required _ServerSyncPayload remotePayload,
  }) {
    for (final server in localServers) {
      _ensureServerSyncMetadata(server);
    }
    for (final server in remotePayload.servers) {
      _ensureServerSyncMetadata(server);
    }

    final tombstones = _pruneTombstones({
      ...localTombstones,
      for (final entry in remotePayload.tombstones.entries)
        entry.key: _laterDate(localTombstones[entry.key], entry.value),
    });
    final existingLocalBySyncId = {
      for (final server in localServers) server.syncId: server,
    };
    final mergedBySyncId = <String, Server>{};
    final removedLocalServerIds = <int>[];

    void consider(Server server, {required bool isLocal}) {
      final deletedAt = tombstones[server.syncId];
      if (deletedAt != null && !server.updatedAt!.isAfter(deletedAt)) {
        if (isLocal) removedLocalServerIds.add(server.id);
        return;
      }

      final current = mergedBySyncId[server.syncId];
      if (current == null || server.updatedAt!.isAfter(current.updatedAt!)) {
        mergedBySyncId[server.syncId] = _copyServer(server);
      }
    }

    for (final server in localServers) {
      consider(server, isLocal: true);
    }
    for (final server in remotePayload.servers) {
      consider(server, isLocal: false);
    }

    var nextId = _nextServerId(localServers);
    final mergedServers = mergedBySyncId.values.toList()
      ..sort((a, b) {
        final sortCompare = a.sortIndex.compareTo(b.sortIndex);
        if (sortCompare != 0) return sortCompare;
        return (a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0));
      });
    for (var i = 0; i < mergedServers.length; i++) {
      final server = mergedServers[i];
      final existingLocal = existingLocalBySyncId[server.syncId];
      if (existingLocal != null) {
        server.id = existingLocal.id;
      } else {
        server.id = nextId++;
      }
      server.sortIndex = i;
    }

    final localPayload = _ServerSyncPayload(
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      servers: localServers,
      tombstones: _pruneTombstones(localTombstones),
      apiKeys: const {},
    );
    final mergedPayload = _ServerSyncPayload(
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      servers: mergedServers,
      tombstones: tombstones,
      apiKeys: const {},
    );

    return _ServerSyncMergeResult(
      servers: mergedServers,
      tombstones: tombstones,
      removedLocalServerIds: removedLocalServerIds,
      changedLocalServers:
          localPayload.serversJson != mergedPayload.serversJson,
      changedLocalTombstones:
          localPayload.tombstonesJson != mergedPayload.tombstonesJson,
    );
  }

  Server _copyServer(Server server) {
    return Server.fromJson(server.toJson());
  }

  Server? _serverById(List<Server> servers, int id) {
    for (final server in servers) {
      if (server.id == id) return server;
    }
    return null;
  }

  DateTime _laterDate(DateTime? first, DateTime second) {
    if (first == null) return second;
    return first.isAfter(second) ? first : second;
  }

  DateTime _payloadUpdatedAt(
    List<Server> servers,
    Map<String, DateTime> tombstones,
  ) {
    var updatedAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    for (final server in servers) {
      final serverUpdatedAt = server.updatedAt;
      if (serverUpdatedAt != null && serverUpdatedAt.isAfter(updatedAt)) {
        updatedAt = serverUpdatedAt;
      }
    }
    for (final tombstoneUpdatedAt in tombstones.values) {
      if (tombstoneUpdatedAt.isAfter(updatedAt)) {
        updatedAt = tombstoneUpdatedAt;
      }
    }
    return updatedAt;
  }

  DateTime? _dateTimeFromPrefs(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> _markSyncAttempt() async {
    await _prefs.setString(
      _serverSyncLastAttemptedAtKey,
      DateTime.now().toUtc().toIso8601String(),
    );
    _syncStatusController.add(null);
  }

  Future<void> _markSyncSuccess() async {
    await _prefs.setString(
      _serverSyncLastSucceededAtKey,
      DateTime.now().toUtc().toIso8601String(),
    );
    await _prefs.remove(_serverSyncLastErrorKey);
    _syncStatusController.add(null);
  }

  Future<void> _markSyncFailure(String error) async {
    await _prefs.setString(_serverSyncLastErrorKey, error);
    _syncStatusController.add(null);
  }

  Future<void> _markWebDavSyncAttempt() async {
    await _prefs.setString(
      _webDavSyncLastAttemptedAtKey,
      DateTime.now().toUtc().toIso8601String(),
    );
    _syncStatusController.add(null);
  }

  Future<void> _markWebDavSyncSuccess() async {
    await _prefs.setString(
      _webDavSyncLastSucceededAtKey,
      DateTime.now().toUtc().toIso8601String(),
    );
    await _prefs.remove(_webDavSyncLastErrorKey);
    _syncStatusController.add(null);
  }

  Future<void> _markWebDavSyncFailure(String error) async {
    await _prefs.setString(_webDavSyncLastErrorKey, error);
    _syncStatusController.add(null);
  }

  String _syncErrorMessage(Object error) {
    final message = error.toString().trim();
    if (message.isEmpty) return 'unknown_error';
    return message;
  }

  String _webDavSyncErrorCode(Object error) {
    if (error is FormatException) return 'webdav_invalid_url';
    if (error is WebDavSyncException) {
      final operation = switch (error.operation) {
        WebDavSyncOperation.read => 'read',
        WebDavSyncOperation.write => 'write',
        WebDavSyncOperation.createDirectory => 'mkcol',
      };
      return 'webdav_${operation}_http_${error.statusCode ?? 'unknown'}';
    }
    return _syncErrorMessage(error);
  }

  Future<T?> _tryCloudOperation<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } catch (_) {
      return null;
    }
  }
}

class ServerSyncStatus {
  const ServerSyncStatus({
    required this.enabled,
    required this.iCloudAvailable,
    required this.lastAttemptedAt,
    required this.lastSucceededAt,
    required this.lastError,
  });

  final bool enabled;
  final bool iCloudAvailable;
  final DateTime? lastAttemptedAt;
  final DateTime? lastSucceededAt;
  final String? lastError;
}

class WebDavSyncStatus {
  const WebDavSyncStatus({
    required this.enabled,
    required this.configured,
    required this.url,
    required this.lastAttemptedAt,
    required this.lastSucceededAt,
    required this.lastError,
  });

  final bool enabled;
  final bool configured;
  final String url;
  final DateTime? lastAttemptedAt;
  final DateTime? lastSucceededAt;
  final String? lastError;
}

final serverSyncStatusProvider = FutureProvider<ServerSyncStatus>((ref) async {
  final storage = ref.watch(storageServiceProvider);
  final subscription = storage.syncStatusChanged.listen((_) {
    ref.invalidateSelf();
  });
  ref.onDispose(subscription.cancel);
  return storage.getServerSyncStatus();
});

final webDavSyncStatusProvider = FutureProvider<WebDavSyncStatus>((ref) async {
  final storage = ref.watch(storageServiceProvider);
  final subscription = storage.syncStatusChanged.listen((_) {
    ref.invalidateSelf();
  });
  ref.onDispose(subscription.cancel);
  return storage.getWebDavSyncStatus();
});

class _ServerSyncPayload {
  _ServerSyncPayload({
    required this.updatedAt,
    required this.servers,
    required this.tombstones,
    required this.apiKeys,
  });

  final DateTime updatedAt;
  final List<Server> servers;
  final Map<String, DateTime> tombstones;
  final Map<String, String> apiKeys;

  static _ServerSyncPayload? tryDecode(String? content) {
    if (content == null || content.trim().isEmpty) return null;
    try {
      final json = jsonDecode(content);
      if (json is! Map) return null;

      final rawServers = json['servers'];
      final rawTombstones = json['tombstones'];
      final servers = rawServers is List
          ? rawServers
                .whereType<Map>()
                .map((item) => Server.fromJson(Map<String, Object?>.from(item)))
                .toList()
          : <Server>[];
      return _ServerSyncPayload(
        updatedAt:
            DateTime.tryParse('${json['updatedAt']}') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        servers: servers,
        tombstones: _decodeTombstones(rawTombstones),
        apiKeys: _decodeApiKeys(rawServers),
      );
    } catch (_) {
      return null;
    }
  }

  static Map<String, DateTime> _decodeTombstones(Object? rawTombstones) {
    if (rawTombstones is! Map) return {};
    final tombstones = <String, DateTime>{};
    for (final entry in rawTombstones.entries) {
      final deletedAt = entry.value is String
          ? DateTime.tryParse(entry.value as String)
          : null;
      if (deletedAt != null) {
        tombstones[entry.key.toString()] = deletedAt;
      }
    }
    return tombstones;
  }

  static Map<String, String> _decodeApiKeys(Object? rawServers) {
    if (rawServers is! List) return const {};
    final apiKeys = <String, String>{};
    for (final item in rawServers.whereType<Map>()) {
      final syncId = item['syncId']?.toString() ?? '';
      final apiKey = item['apiKey']?.toString() ?? '';
      if (syncId.isNotEmpty && apiKey.isNotEmpty) {
        apiKeys[syncId] = apiKey;
      }
    }
    return apiKeys;
  }

  String get canonicalJson => const JsonEncoder.withIndent('  ').convert({
    'schemaVersion': 1,
    'updatedAt': updatedAt.toIso8601String(),
    'servers': servers.map(_serverCloudJson).toList()
      ..sort(
        (a, b) => (a['syncId'] as String).compareTo(b['syncId'] as String),
      ),
    'tombstones': tombstonesJsonMap,
  });

  String get serversJson => jsonEncode(
    servers.map(_serverCloudJson).toList()..sort(
      (a, b) => (a['syncId'] as String).compareTo(b['syncId'] as String),
    ),
  );

  String get tombstonesJson => jsonEncode(tombstonesJsonMap);

  Map<String, String> get tombstonesJsonMap {
    final sortedKeys = tombstones.keys.toList()..sort();
    return {
      for (final key in sortedKeys) key: tombstones[key]!.toIso8601String(),
    };
  }

  Map<String, Object?> _serverCloudJson(Server server) {
    final json = {
      'syncId': server.syncId,
      'name': server.name,
      'host': server.host,
      'port': server.port,
      'isHttps': server.isHttps,
      'allowInsecureConnections': server.allowInsecureConnections,
      'sortIndex': server.sortIndex,
      'createdAt': server.createdAt?.toIso8601String(),
      'updatedAt': server.updatedAt?.toIso8601String(),
    };
    final apiKey = apiKeys[server.syncId];
    if (apiKey != null && apiKey.isNotEmpty) {
      json['apiKey'] = apiKey;
    }
    return json;
  }
}

class _ServerSyncMergeResult {
  _ServerSyncMergeResult({
    required this.servers,
    required this.tombstones,
    required this.removedLocalServerIds,
    required this.changedLocalServers,
    required this.changedLocalTombstones,
  });

  final List<Server> servers;
  final Map<String, DateTime> tombstones;
  final List<int> removedLocalServerIds;
  final bool changedLocalServers;
  final bool changedLocalTombstones;
}
