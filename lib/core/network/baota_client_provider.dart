import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../presentation/features/settings/providers/app_settings_provider.dart';
import '../../domain/entities/panel_type.dart';
import '../storage/storage_service.dart';
import '../utils/server_host_normalizer.dart';
import 'baota_client.dart';
import 'dio_client.dart';

/// 按服务器缓存宝塔客户端。
///
/// 编辑面板（地址、密钥、证书）后由 `ServersNotifier` 主动 invalidate。
final baotaClientProvider = FutureProvider.family<BaotaClient, int>((
  ref,
  serverId,
) async {
  final storage = ref.watch(storageServiceProvider);
  final server = await storage.getServer(serverId);
  if (server == null) {
    throw StateError('服务器不存在: $serverId');
  }
  final apiKey =
      await storage.getPanelApiKey(serverId, PanelType.baota) ?? '';
  if (apiKey.isEmpty) {
    throw StateError('宝塔 API 密钥为空');
  }
  final settings = await ref.watch(appSettingsControllerProvider.future);
  final userAgent = await DioClient.defaultUserAgent();

  final client = BaotaClient(
    baseUrl: server.baotaBaseUrl.toString(),
    apiKey: apiKey,
    requestTimeout: Duration(seconds: settings.requestTimeoutSeconds),
    customHeaders: settings.customHeaders,
    userAgent: userAgent,
    allowInsecureConnections: server.baotaAllowInsecureConnections,
  );
  ref.onDispose(client.dispose);
  return client;
});

/// 一次性宝塔探测客户端，用于添加面板时的连接测试。
Future<BaotaClient> createBaotaProbeClient({
  required String host,
  required int port,
  required String apiKey,
  required bool isHttps,
  int requestTimeoutSeconds =
      AppSettingsController.defaultRequestTimeoutSeconds,
  Map<String, String> customHeaders = const {},
  bool allowInsecureConnections = false,
}) async {
  final userAgent = await DioClient.defaultUserAgent();
  final baseUrl = buildServerBaseUrl(host: host, port: port, isHttps: isHttps);
  return BaotaClient(
    baseUrl: baseUrl,
    apiKey: apiKey,
    requestTimeout: Duration(seconds: requestTimeoutSeconds),
    customHeaders: customHeaders,
    userAgent: userAgent,
    allowInsecureConnections: allowInsecureConnections,
  );
}
