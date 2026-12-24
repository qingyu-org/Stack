import '../../dto/baota/baota_total_modern_dtos.dart';
import '../baota_api.dart';

/// 新版网站监控报表（`monitor` 插件）接口。
///
/// 新版插件不再走 `/plugin?action=a&name=monitor&s=…`，而是自己的一组
/// `/monitor/*.json` 路由，参数走 urlencoded 表单，有的接口直接返回数组。
/// 这些接口没有公开文档，字段按面板 4.4.x 的真实返回实现，解析保持宽容：
/// 未知字段忽略、缺失字段按 0/空处理。
class BaotaTotalModernApi {
  const BaotaTotalModernApi(this._api);

  final BaotaApi _api;

  /// 面板里配置了监控的站点（`get_site_names.json`）。
  Future<List<BaotaTotalModernSite>> getSites() async {
    final data = await _api.client.post('/monitor/get_site_names.json');
    final list = data is List ? data : const [];
    return [
      for (final item in list)
        if (item is Map)
          BaotaTotalModernSite.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// 汇总（`get_overview`）：近三天、TOP5 站点与近 7 天趋势。
  Future<BaotaTotalModernOverview> getOverview({
    String metric = 'traffic',
    String order = 'desc',
  }) async {
    final data = await _api.client.post('/project/monitor/get_overview', {
      'metric': metric,
      'order': order,
    });
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    final payload = map['data'] is Map
        ? Map<String, dynamic>.from(map['data'] as Map)
        : map;
    return BaotaTotalModernOverview.fromJson(payload);
  }

  /// 站点列表（`get_site_list.json`）：指定日期区间内每个站点的统计。
  Future<BaotaTotalModernSiteList> getSiteList({
    required DateTime start,
    required DateTime end,
    int rows = 20,
    int page = 1,
  }) async {
    final data = await _api.client.post('/monitor/get_site_list.json', {
      'start_date': _date(start),
      'end_date': _date(end),
      'rows': rows,
      'p': page,
      'sort_by': 'pv_number',
      'sort_reverse': 1,
    });
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    return BaotaTotalModernSiteList.fromJson(map);
  }

  /// 单站点实时数据（`get_site_real_time.json`）。
  Future<BaotaTotalModernRealtime> getSiteRealtime(String siteName) async {
    final data = await _api.client.post('/monitor/get_site_real_time.json', {
      'SiteName': siteName,
    });
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    return BaotaTotalModernRealtime.fromJson(map);
  }

  /// 近 N 天按天汇总（`get_site_total_list_custom.json`）。
  Future<List<BaotaTotalModernDay>> getSiteDaily(
    String siteName, {
    DateTime? start,
    DateTime? end,
  }) async {
    final now = DateTime.now();
    final data = await _api.client
        .post('/monitor/get_site_total_list_custom.json', {
          'SiteName': siteName,
          'start_date': _date(start ?? now.subtract(const Duration(days: 29))),
          'end_date': _date(end ?? now),
        });
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    final list = map['list'] is List ? map['list'] as List : const [];
    return [
      for (final item in list)
        if (item is Map)
          BaotaTotalModernDay.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// 近十分钟活跃用户（`get_ten_minutes_user.json`）。
  Future<BaotaTotalModernTenMinute> getTenMinuteUsers(String siteName) async {
    final data = await _api.client.post('/monitor/get_ten_minutes_user.json', {
      'SiteName': siteName,
    });
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    return BaotaTotalModernTenMinute.fromJson(map);
  }

  static String _date(DateTime value) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)}';
  }
}
