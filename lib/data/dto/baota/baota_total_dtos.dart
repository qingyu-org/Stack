import 'baota_parsing.dart';

int _intOf(Object? value) => baotaInt(value) ?? 0;

Map<String, dynamic> _totalMap(Map<String, dynamic> json) {
  final total = json['total'];
  return total is Map ? Map<String, dynamic>.from(total) : json;
}

/// 网站监控报表（`total` 插件）的单个站点今日概览。
class BaotaTotalSite {
  const BaotaTotalSite({
    required this.name,
    required this.enabled,
    required this.dayPv,
    required this.dayUv,
    required this.dayIp,
    required this.dayNetwork,
    required this.dayRequest,
    required this.daySpider,
    required this.network,
    required this.request,
  });

  final String name;
  final bool enabled;
  final int dayPv;
  final int dayUv;
  final int dayIp;
  final int dayNetwork;
  final int dayRequest;
  final int daySpider;
  final int network;
  final int request;

  factory BaotaTotalSite.fromJson(Map<String, dynamic> json) {
    final total = _totalMap(json);
    return BaotaTotalSite(
      name: baotaFirstString(json, ['site_name', 'siteName', 'name']),
      enabled: baotaBool(json['open']) ?? false,
      dayPv: _intOf(total['day_pv']),
      dayUv: _intOf(total['day_uv']),
      dayIp: _intOf(total['day_ip']),
      dayNetwork: _intOf(total['day_network']),
      dayRequest: _intOf(total['day_request']),
      daySpider: _intOf(total['day_spider']),
      network: _intOf(total['network']),
      request: _intOf(total['request']),
    );
  }
}

/// `get_sites`：全局监控开关 + 各站点今日数据。
class BaotaTotalOverview {
  const BaotaTotalOverview({required this.enabled, required this.sites});

  final bool enabled;
  final List<BaotaTotalSite> sites;

  int get totalPv => sites.fold(0, (sum, site) => sum + site.dayPv);
  int get totalUv => sites.fold(0, (sum, site) => sum + site.dayUv);
  int get totalIp => sites.fold(0, (sum, site) => sum + site.dayIp);
  int get totalNetwork =>
      sites.fold(0, (sum, site) => sum + site.dayNetwork);
  int get totalRequest =>
      sites.fold(0, (sum, site) => sum + site.dayRequest);

  factory BaotaTotalOverview.fromJson(Map<String, dynamic> json) {
    final rawSites = json['data'] is List
        ? json['data'] as List
        : json['sites'] is List
        ? json['sites'] as List
        : const [];
    return BaotaTotalOverview(
      enabled: baotaBool(json['open']) ?? false,
      sites: [
        for (final item in rawSites)
          if (item is Map)
            BaotaTotalSite.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }
}

/// `get_total_bysite`：单站点当日/累计汇总。
class BaotaTotalSiteSummary {
  const BaotaTotalSiteSummary({
    required this.dayNetwork,
    required this.dayPv,
    required this.dayUv,
    required this.dayIp,
    required this.dayRequest,
    required this.dayPost,
    required this.dayGet,
    required this.dayPut,
    required this.day500,
    required this.day502,
    required this.day503,
    required this.network,
    required this.request,
  });

  final int dayNetwork;
  final int dayPv;
  final int dayUv;
  final int dayIp;
  final int dayRequest;
  final int dayPost;
  final int dayGet;
  final int dayPut;
  final int day500;
  final int day502;
  final int day503;
  final int network;
  final int request;

  factory BaotaTotalSiteSummary.fromJson(Map<String, dynamic> json) {
    final total = _totalMap(json);
    return BaotaTotalSiteSummary(
      dayNetwork: _intOf(total['day_network']),
      dayPv: _intOf(total['day_pv']),
      dayUv: _intOf(total['day_uv']),
      dayIp: _intOf(total['day_ip']),
      dayRequest: _intOf(total['day_request']),
      dayPost: _intOf(total['day_post'] ?? total['day_POST']),
      dayGet: _intOf(total['day_get'] ?? total['day_GET']),
      dayPut: _intOf(total['day_put'] ?? total['day_PUT']),
      day500: _intOf(total['day_500']),
      day502: _intOf(total['day_502']),
      day503: _intOf(total['day_503']),
      network: _intOf(total['network']),
      request: _intOf(total['request']),
    );
  }
}

/// 单日流量统计。
class BaotaTotalDayStats {
  const BaotaTotalDayStats({
    required this.date,
    required this.size,
    required this.request,
    required this.pv,
    required this.uv,
    required this.ip,
    required this.post,
    required this.get,
    required this.err500,
    required this.err502,
    required this.err503,
  });

  final String date;
  final int size;
  final int request;
  final int pv;
  final int uv;
  final int ip;
  final int post;
  final int get;
  final int err500;
  final int err502;
  final int err503;

  factory BaotaTotalDayStats.fromJson(Map<String, dynamic> json) {
    return BaotaTotalDayStats(
      date: baotaFirstString(json, ['date', 'day']),
      size: _intOf(json['size'] ?? json['network']),
      request: _intOf(json['request']),
      pv: _intOf(json['pv']),
      uv: _intOf(json['uv']),
      ip: _intOf(json['ip']),
      post: _intOf(json['post'] ?? json['POST']),
      get: _intOf(json['get'] ?? json['GET']),
      err500: _intOf(json['500']),
      err502: _intOf(json['502']),
      err503: _intOf(json['503']),
    );
  }
}

class BaotaTotalTraffic {
  const BaotaTotalTraffic({
    required this.days,
    required this.totalSize,
    required this.totalRequest,
  });

  final List<BaotaTotalDayStats> days;
  final int totalSize;
  final int totalRequest;

  factory BaotaTotalTraffic.fromJson(Map<String, dynamic> json) {
    final rawDays = json['days'];
    return BaotaTotalTraffic(
      days: [
        if (rawDays is List)
          for (final item in rawDays)
            if (item is Map)
              BaotaTotalDayStats.fromJson(Map<String, dynamic>.from(item)),
      ],
      totalSize: _intOf(json['total_size']),
      totalRequest: _intOf(json['total_request']),
    );
  }
}

class BaotaTotalSpiderDay {
  const BaotaTotalSpiderDay({
    required this.date,
    required this.total,
    required this.baidu,
    required this.google,
    required this.other,
  });

  final String date;
  final int total;
  final int baidu;
  final int google;
  final int other;

  factory BaotaTotalSpiderDay.fromJson(Map<String, dynamic> json) {
    var baidu = 0;
    var google = 0;
    var total = 0;
    json.forEach((key, value) {
      if (key == 'date') return;
      final count = _intOf(value);
      total += count;
      final lower = key.toLowerCase();
      if (lower.contains('baidu')) {
        baidu += count;
      } else if (lower.contains('google')) {
        google += count;
      }
    });
    return BaotaTotalSpiderDay(
      date: baotaFirstString(json, ['date', 'day']),
      total: total,
      baidu: baidu,
      google: google,
      other: total - baidu - google,
    );
  }
}

class BaotaTotalSpiderReport {
  const BaotaTotalSpiderReport({
    required this.days,
    required this.totalDay,
    required this.totalAll,
  });

  final List<BaotaTotalSpiderDay> days;
  final int totalDay;
  final int totalAll;

  factory BaotaTotalSpiderReport.fromJson(Map<String, dynamic> json) {
    final rawDays = json['days'];
    return BaotaTotalSpiderReport(
      days: [
        if (rawDays is List)
          for (final item in rawDays)
            if (item is Map)
              BaotaTotalSpiderDay.fromJson(Map<String, dynamic>.from(item)),
      ],
      totalDay: _intOf(json['total_day']),
      totalAll: _intOf(json['total_all']),
    );
  }
}

class BaotaTotalRegion {
  const BaotaTotalRegion({
    required this.area,
    required this.count,
    required this.percentage,
  });

  final String area;
  final int count;
  final String percentage;

  factory BaotaTotalRegion.fromJson(Map<String, dynamic> json) {
    return BaotaTotalRegion(
      area: baotaFirstString(json, ['area', 'name']),
      count: _intOf(json['num'] ?? json['count']),
      percentage: baotaFirstString(json, ['percentage', 'percent']),
    );
  }
}
