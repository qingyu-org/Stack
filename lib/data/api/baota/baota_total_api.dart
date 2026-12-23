import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_total_dtos.dart';
import '../baota_api.dart';
import 'baota_plugin_call.dart';

/// 宝塔网站监控报表（`total` 插件）接口。
///
/// 插件全部通过 `/plugin?action=a&name=total&s=<method>` 分发。开关类接口是
/// “切换”语义，这里都先读取当前状态再决定是否调用，避免重复点击切回去。
class BaotaTotalApi {
  const BaotaTotalApi(this._api);

  final BaotaApi _api;

  static const pluginName = 'total';

  BaotaPluginCall get _call => BaotaPluginCall(_api, pluginName);

  Future<BaotaTotalOverview> getOverview({String? today}) async {
    final data = await _call.map(
      'get_sites',
      {if (today != null && today.isNotEmpty) 'today': today},
    );
    _ensureOk(data, 'get_sites');
    return BaotaTotalOverview.fromJson(data);
  }

  Future<void> setEnabled(bool enabled) async {
    final overview = await getOverview();
    if (overview.enabled == enabled) return;
    final data = await _call.map('set_status');
    _ensureOk(data, 'set_status');
  }

  Future<void> setSiteEnabled(String siteName, bool enabled) async {
    final data = await _call.map('set_site_value', {
      'siteName': siteName,
      's_key': 'open',
      's_value': enabled ? 'true' : 'false',
    });
    _ensureOk(data, 'set_site_value');
  }

  Future<BaotaTotalSiteSummary> getSiteSummary(
    String siteName, {
    String? today,
  }) async {
    final data = await _call.map('get_total_bysite', {
      'siteName': siteName,
      if (today != null && today.isNotEmpty) 'today': today,
    });
    _ensureOk(data, 'get_total_bysite');
    return BaotaTotalSiteSummary.fromJson(data);
  }

  Future<BaotaTotalTraffic> getSiteTraffic(String siteName) async {
    final data = await _call.map('get_site_network_all', {
      'siteName': siteName,
    });
    _ensureOk(data, 'get_site_network_all');
    return BaotaTotalTraffic.fromJson(data);
  }

  Future<BaotaTotalSpiderReport> getSiteSpiders(String siteName) async {
    final data = await _call.map('get_site_total_byspider', {
      'siteName': siteName,
    });
    _ensureOk(data, 'get_site_total_byspider');
    return BaotaTotalSpiderReport.fromJson(data);
  }

  Future<List<BaotaTotalRegion>> getSiteRegions(
    String siteName, {
    String? day,
  }) async {
    final data = await _call.map('get_site_total_byarea', {
      'siteName': siteName,
      's_day': day != null && day.isNotEmpty ? day : 'total',
    });
    _ensureOk(data, 'get_site_total_byarea');
    final raw = data['total'];
    final list = raw is List ? raw : const [];
    return [
      for (final item in list)
        if (item is Map)
          BaotaTotalRegion.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  static void _ensureOk(Map<String, dynamic> data, String method) {
    final status = data['status'];
    final failed = status == false || status == 'false' || status == 0;
    if (!failed) return;
    final message = data['msg']?.toString().trim() ?? '';
    throw ApiBusinessException(
      400,
      message.isEmpty ? '网站监控接口 $method 调用失败' : message,
    );
  }
}
