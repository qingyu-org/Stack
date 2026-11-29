import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔系统状态接口。
class BaotaSystemApi {
  const BaotaSystemApi(this._client);

  final BaotaClient _client;

  static const systemPath = '/system';

  Future<BaotaOverview> getOverview() async {
    final system = await _getAction('GetSystemTotal');
    final systemJson = system is Map
        ? Map<String, dynamic>.from(system)
        : <String, dynamic>{};

    Object? disk;
    try {
      disk = await _getAction('GetDiskInfo');
    } catch (_) {
      // 磁盘信息在部分精简面板不可用，不影响系统概览。
    }

    Object? network;
    try {
      network = await _getAction('GetNetWork');
    } catch (_) {
      // 网络速率同样按可选能力处理。
    }

    return BaotaOverview.fromResponses(
      systemJson,
      diskJson: disk,
      networkJson: network,
    );
  }

  Future<Object?> _getAction(String action) {
    return _client.postForm(systemPath, query: {'action': action});
  }
}
