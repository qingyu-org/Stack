import 'baota_parsing.dart';

/// 新版网站监控报表（`monitor` 插件）的数据模型。
///
/// 字段来自面板 4.4.x 的真实返回，例如：
/// - `get_site_names.json` 直接返回数组 `[{id, name, ps, default, cn_name}]`
/// - `get_overview` 返回 `{data: {date_range, overview_three_days, top5_sites, trend_7days}}`
/// - `get_site_list.json` 返回 `{global: {...}, list: {row, shift, page, data: [...]}}`
/// - `get_site_total_list_custom.json` 返回 `{list: [{date: 20261122, ...}]}`
///
/// 解析一律宽容：数字可能是 int/double/字符串，缺失字段按 0 或空处理。

int _int(Object? value) => baotaInt(value) ?? 0;

/// 面板里的一个受监控站点。
class BaotaTotalModernSite {
  const BaotaTotalModernSite({
    required this.id,
    required this.name,
    required this.remark,
    required this.isDefault,
  });

  final int id;
  final String name;
  final String remark;
  final bool isDefault;

  String get label => remark.isEmpty ? name : '$name · $remark';

  factory BaotaTotalModernSite.fromJson(Map<String, dynamic> json) {
    return BaotaTotalModernSite(
      id: _int(json['id']),
      name: baotaFirstString(json, ['name', 'site_name', 'cn_name']),
      remark: baotaFirstString(json, ['ps', 'remark']),
      isDefault: baotaBool(json['default']) ?? false,
    );
  }
}

/// 一天的统计指标，`get_overview` / `get_site_list` / 每日列表共用。
class BaotaTotalModernMetrics {
  const BaotaTotalModernMetrics({
    required this.request,
    required this.sentBytes,
    required this.recvBytes,
    required this.getCount,
    required this.postCount,
    required this.ipCount,
    required this.pv,
    required this.uv,
    required this.pcCount,
    required this.mobileCount,
    required this.spiderCount,
    required this.slowCount,
    required this.status200,
    required this.status404,
    required this.status500,
    required this.status502,
    required this.status504,
    required this.avgTakeTime,
  });

  final int request;
  final int sentBytes;
  final int recvBytes;
  final int getCount;
  final int postCount;
  final int ipCount;
  final int pv;
  final int uv;
  final int pcCount;
  final int mobileCount;
  final int spiderCount;
  final int slowCount;
  final int status200;
  final int status404;
  final int status500;
  final int status502;
  final int status504;
  final int avgTakeTime;

  /// 上行 + 下行，与面板“流量”口径一致。
  int get bytes => sentBytes + recvBytes;

  int get errorCount => status500 + status502 + status504;

  static const empty = BaotaTotalModernMetrics(
    request: 0,
    sentBytes: 0,
    recvBytes: 0,
    getCount: 0,
    postCount: 0,
    ipCount: 0,
    pv: 0,
    uv: 0,
    pcCount: 0,
    mobileCount: 0,
    spiderCount: 0,
    slowCount: 0,
    status200: 0,
    status404: 0,
    status500: 0,
    status502: 0,
    status504: 0,
    avgTakeTime: 0,
  );

  factory BaotaTotalModernMetrics.fromJson(Map<String, dynamic> json) {
    return BaotaTotalModernMetrics(
      request: _int(json['request'] ?? json['req_count']),
      sentBytes: _int(json['sent_bytes'] ?? json['traffic_bytes']),
      recvBytes: _int(json['recv_bytes']),
      getCount: _int(json['method_get']),
      postCount: _int(json['method_post']),
      ipCount: _int(json['ip_number'] ?? json['ip_count']),
      pv: _int(json['pv_number'] ?? json['pv']),
      uv: _int(json['uv_number'] ?? json['uv']),
      pcCount: _int(json['pc_count']),
      mobileCount: _int(json['mobile_count']),
      spiderCount: _int(json['spider_count']),
      slowCount: _int(json['slow_count']),
      status200: _int(json['status_200']),
      status404: _int(json['status_404']),
      status500: _int(json['status_500']),
      status502: _int(json['status_502']),
      status504: _int(json['status_504']),
      avgTakeTime: _int(json['avg_take_time'] ?? json['avg_take']),
    );
  }
}

/// 环比变化（`compare_vs_yesterday` 的单项）。
class BaotaTotalModernCompare {
  const BaotaTotalModernCompare({
    required this.absolute,
    required this.percent,
    required this.trend,
  });

  final num absolute;
  final double percent;

  /// `up` / `down` / `flat`。
  final String trend;

  factory BaotaTotalModernCompare.fromJson(Object? value) {
    if (value is! Map) {
      return const BaotaTotalModernCompare(
        absolute: 0,
        percent: 0,
        trend: 'flat',
      );
    }
    final json = Map<String, dynamic>.from(value);
    return BaotaTotalModernCompare(
      absolute: baotaDouble(json['abs']) ?? 0,
      percent: baotaDouble(json['pct']) ?? 0,
      trend: baotaFirstString(json, ['trend']),
    );
  }
}

/// 站点排名项（`top5_sites.items`）。
class BaotaTotalModernSiteRank {
  const BaotaTotalModernSiteRank({required this.site, required this.metrics});

  final String site;
  final BaotaTotalModernMetrics metrics;

  factory BaotaTotalModernSiteRank.fromJson(Map<String, dynamic> json) {
    return BaotaTotalModernSiteRank(
      site: baotaFirstString(json, ['site', 'name', 'site_name']),
      metrics: BaotaTotalModernMetrics.fromJson(json),
    );
  }
}

/// 趋势点（`trend_7days.points`）。
class BaotaTotalModernTrendPoint {
  const BaotaTotalModernTrendPoint({required this.date, required this.metrics});

  final String date;
  final BaotaTotalModernMetrics metrics;

  factory BaotaTotalModernTrendPoint.fromJson(Map<String, dynamic> json) {
    return BaotaTotalModernTrendPoint(
      date: baotaFirstString(json, ['date', 'day']),
      metrics: BaotaTotalModernMetrics.fromJson(json),
    );
  }
}

/// `get_overview` 的完整结果。
class BaotaTotalModernOverview {
  const BaotaTotalModernOverview({
    required this.today,
    required this.yesterday,
    required this.dayBefore,
    required this.compare,
    required this.topSites,
    required this.trend,
    required this.todayDate,
  });

  final BaotaTotalModernMetrics today;
  final BaotaTotalModernMetrics yesterday;
  final BaotaTotalModernMetrics dayBefore;

  /// 今日相对昨日的环比，键为 `traffic` / `req_count` / `ip_count` / `uv` / `pv`。
  final Map<String, BaotaTotalModernCompare> compare;
  final List<BaotaTotalModernSiteRank> topSites;
  final List<BaotaTotalModernTrendPoint> trend;
  final String todayDate;

  factory BaotaTotalModernOverview.fromJson(Map<String, dynamic> json) {
    final range = json['date_range'] is Map
        ? Map<String, dynamic>.from(json['date_range'] as Map)
        : const <String, dynamic>{};
    final threeDays = json['overview_three_days'] is Map
        ? Map<String, dynamic>.from(json['overview_three_days'] as Map)
        : const <String, dynamic>{};

    BaotaTotalModernMetrics dayOf(String key) {
      final value = threeDays[key];
      if (value is! Map) return BaotaTotalModernMetrics.empty;
      return BaotaTotalModernMetrics.fromJson(Map<String, dynamic>.from(value));
    }

    final compare = <String, BaotaTotalModernCompare>{};
    final todayJson = threeDays['today'];
    if (todayJson is Map) {
      final raw = todayJson['compare_vs_yesterday'];
      if (raw is Map) {
        raw.forEach((key, value) {
          compare[key.toString()] = BaotaTotalModernCompare.fromJson(value);
        });
      }
    }

    final top = json['top5_sites'];
    final topItems = top is Map ? top['items'] : null;
    final trend = json['trend_7days'];
    final points = trend is Map ? trend['points'] : null;

    return BaotaTotalModernOverview(
      today: dayOf('today'),
      yesterday: dayOf('yesterday'),
      dayBefore: dayOf('day_before'),
      compare: compare,
      topSites: [
        if (topItems is List)
          for (final item in topItems)
            if (item is Map)
              BaotaTotalModernSiteRank.fromJson(
                Map<String, dynamic>.from(item),
              ),
      ],
      trend: [
        if (points is List)
          for (final item in points)
            if (item is Map)
              BaotaTotalModernTrendPoint.fromJson(
                Map<String, dynamic>.from(item),
              ),
      ],
      todayDate: baotaFirstString(range, ['today']),
    );
  }
}

/// 站点列表（`get_site_list.json`）里的一行。
class BaotaTotalModernSiteRow {
  const BaotaTotalModernSiteRow({
    required this.name,
    required this.remark,
    required this.projectType,
    required this.open,
    required this.metrics,
  });

  final String name;
  final String remark;
  final String projectType;

  /// 面板里该站点是否开启了监控。
  final bool open;
  final BaotaTotalModernMetrics metrics;

  factory BaotaTotalModernSiteRow.fromJson(Map<String, dynamic> json) {
    final total = json['total'] is Map
        ? Map<String, dynamic>.from(json['total'] as Map)
        : const <String, dynamic>{};
    return BaotaTotalModernSiteRow(
      name: baotaFirstString(json, ['name', 'site_name']),
      remark: baotaFirstString(json, ['ps', 'remark']),
      projectType: baotaFirstString(json, ['project_type']),
      open: baotaBool(json['open']) ?? false,
      metrics: BaotaTotalModernMetrics.fromJson(total),
    );
  }
}

/// `get_site_list.json` 的结果：全局合计 + 站点行。
class BaotaTotalModernSiteList {
  const BaotaTotalModernSiteList({
    required this.global,
    required this.rows,
    required this.totalCount,
  });

  final BaotaTotalModernMetrics global;
  final List<BaotaTotalModernSiteRow> rows;
  final int totalCount;

  factory BaotaTotalModernSiteList.fromJson(Map<String, dynamic> json) {
    final global = json['global'];
    final list = json['list'];
    final listMap = list is Map
        ? Map<String, dynamic>.from(list)
        : const <String, dynamic>{};
    final data = listMap['data'];
    final pageHtml = baotaString(listMap['page']);
    final countMatch = RegExp(r'共\s*(\d+)\s*条').firstMatch(pageHtml);
    return BaotaTotalModernSiteList(
      global: global is Map
          ? BaotaTotalModernMetrics.fromJson(Map<String, dynamic>.from(global))
          : BaotaTotalModernMetrics.empty,
      rows: [
        if (data is List)
          for (final item in data)
            if (item is Map)
              BaotaTotalModernSiteRow.fromJson(Map<String, dynamic>.from(item)),
      ],
      totalCount: countMatch == null
          ? (data is List ? data.length : 0)
          : int.tryParse(countMatch.group(1)!) ?? 0,
    );
  }
}

/// 单站点实时数据（`get_site_real_time.json`）。
class BaotaTotalModernRealtime {
  const BaotaTotalModernRealtime({
    required this.siteName,
    required this.totalRequest,
    required this.sentBytes,
    required this.recvBytes,
    required this.avgTake,
    required this.nowRequest,
    required this.nowPv,
    required this.nowUv,
    required this.nowIp,
  });

  final String siteName;
  final int totalRequest;
  final int sentBytes;
  final int recvBytes;
  final int avgTake;
  final int nowRequest;
  final int nowPv;
  final int nowUv;
  final int nowIp;

  int get totalBytes => sentBytes + recvBytes;

  factory BaotaTotalModernRealtime.fromJson(Map<String, dynamic> json) {
    return BaotaTotalModernRealtime(
      siteName: baotaFirstString(json, ['site_name']),
      totalRequest: _int(json['req_total']),
      sentBytes: _int(json['sent_bytes']),
      recvBytes: _int(json['recv_bytes']),
      avgTake: _int(json['avg_take']),
      nowRequest: _int(json['now_req_total']),
      nowPv: _int(json['now_pv_total']),
      nowUv: _int(json['now_uv_total']),
      nowIp: _int(json['now_ip_total']),
    );
  }
}

/// 按天的统计（`get_site_total_list_custom.json` 的 `list` 元素）。
class BaotaTotalModernDay {
  const BaotaTotalModernDay({required this.date, required this.metrics});

  /// 面板返回 `20261122` 这种 `yyyyMMdd` 整数，这里统一成 `2026-11-22`。
  final String date;
  final BaotaTotalModernMetrics metrics;

  factory BaotaTotalModernDay.fromJson(Map<String, dynamic> json) {
    return BaotaTotalModernDay(
      date: _formatDay(json['date']),
      metrics: BaotaTotalModernMetrics.fromJson(json),
    );
  }

  static String _formatDay(Object? value) {
    final text = baotaString(value).trim();
    if (text.length == 8 && int.tryParse(text) != null) {
      return '${text.substring(0, 4)}-${text.substring(4, 6)}-'
          '${text.substring(6, 8)}';
    }
    return text;
  }
}

/// 近十分钟活跃用户（`get_ten_minutes_user.json`）。
class BaotaTotalModernTenMinute {
  const BaotaTotalModernTenMinute({required this.points, required this.total});

  /// 分钟时间点 → 活跃用户数。
  final Map<String, int> points;
  final int total;

  factory BaotaTotalModernTenMinute.fromJson(Map<String, dynamic> json) {
    final minutes = json['minutes'];
    return BaotaTotalModernTenMinute(
      points: {
        if (minutes is Map)
          for (final entry in minutes.entries)
            entry.key.toString(): _int(entry.value),
      },
      total: _int(json['total']),
    );
  }
}
