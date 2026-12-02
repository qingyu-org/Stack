import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔系统状态接口。
class BaotaSystemApi {
  const BaotaSystemApi(this._client);

  final BaotaClient _client;

  static const systemPath = '/system';

  /// 概览数据由三个接口拼成：
  /// - `GetSystemTotal`：版本、运行时间、CPU 核心数、可用内存；
  /// - `GetNetWork`：实时 CPU/内存/负载、磁盘、网卡速率、站点与数据库计数；
  /// - `GetDiskInfo`：磁盘分区（部分版本比 GetNetWork 更完整）。
  ///
  /// 任一接口不可用时只丢失对应字段，不能让整页失败。
  Future<BaotaOverview> getOverview({String fallbackHostname = ''}) async {
    Object? network;
    Object? networkError;
    try {
      network = await _getAction('GetNetWork');
    } catch (error) {
      // 老版本没有 GetNetWork 时仍可用 GetSystemTotal 展示基础信息。
      networkError = error;
    }

    Object? total;
    Object? totalError;
    try {
      total = await _getAction('GetSystemTotal');
    } catch (error) {
      // 运行时间/版本缺失时由 GetNetWork 补齐。
      totalError = error;
    }

    // 连接测试依赖这里把鉴权/网络/证书错误抛出去；只有两个接口都失败时
    // 才判定面板不可用。任一个成功就返回可展示的部分数据。
    if (network == null && total == null) {
      throw totalError ?? networkError!;
    }

    Object? disk;
    try {
      disk = await _getAction('GetDiskInfo');
    } catch (_) {
      // 磁盘信息在部分精简面板不可用，不影响系统概览。
    }

    final systemJson = total is Map
        ? Map<String, dynamic>.from(total)
        : <String, dynamic>{};
    return BaotaOverview.fromResponses(
      systemJson,
      diskJson: disk,
      networkJson: network,
      fallbackHostname: fallbackHostname,
    );
  }

  /// 实时网络/负载明细，供系统监控页使用。
  Future<Map<String, dynamic>> getNetworkDetail() async {
    final data = await _getAction('GetNetWork');
    return data is Map ? Map<String, dynamic>.from(data) : const {};
  }

  Future<Object?> _getAction(String action) {
    return _client.postForm(systemPath, query: {'action': action});
  }
}
