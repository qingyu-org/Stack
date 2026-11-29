import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/baota_client.dart';
import '../../../../core/storage/storage_service.dart';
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
      return BaotaRepositoryImpl(client);
    });

final baotaOverviewProvider = FutureProvider.autoDispose
    .family<BaotaOverview, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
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
