import 'baota_parsing.dart';

/// 宝塔 Nginx 防火墙（`btwaf` 插件）概览。
///
/// 只有安装了防火墙插件并启用时才有数据；基础版/未安装返回 `null`。
class BaotaWafOverview {
  const BaotaWafOverview({
    required this.enabled,
    required this.logEnabled,
    required this.totalBlocks,
    required this.rules,
    required this.logs,
    this.todayRequests,
    this.maliciousRequests,
    this.isolatedTrojan,
    this.qps,
  });

  final bool enabled;
  final bool logEnabled;

  /// 今日/统计周期内的拦截次数（面板 `get_total.total`）。
  final int totalBlocks;

  /// 以下指标只在面板/插件返回对应字段时展示；缺失时界面显示占位符，
  /// 不用 0 伪装成真实数据。
  final int? todayRequests;
  final int? maliciousRequests;
  final int? isolatedTrojan;
  final double? qps;

  /// 各规则拦截次数，例如 SQL 注入、CC、扫描器。
  final List<BaotaWafRuleStat> rules;

  /// 最近的拦截记录。
  final List<BaotaWafLog> logs;

  factory BaotaWafOverview.fromJson({
    required Map<String, dynamic> config,
    required Map<String, dynamic> total,
    required Map<String, dynamic> logs,
  }) {
    final rawLogs = logs['msg'];
    final logMap = rawLogs is Map ? Map<String, dynamic>.from(rawLogs) : logs;
    final rows = logMap['data'] ?? logMap['list'];
    return BaotaWafOverview(
      enabled: baotaBool(config['open']) ?? false,
      logEnabled: baotaBool(config['log']) ?? false,
      totalBlocks: baotaInt(total['total']) ?? 0,
      todayRequests: baotaFirstInt(total, [
        'requests',
        'request',
        'today_request',
        'day_request',
        'total_request',
      ]),
      maliciousRequests: baotaFirstInt(total, [
        'malicious',
        'attack',
        'safe_total',
        'malicious_request',
      ]),
      isolatedTrojan: baotaFirstInt(total, [
        'trojan',
        'isolated_trojan',
        'trojan_total',
      ]),
      qps: baotaFirstDouble(total, ['qps', 'real_qps', 'current_qps']),
      rules: [
        if (total['rules'] is List)
          for (final item in total['rules'] as List)
            if (item is Map)
              BaotaWafRuleStat(
                name: baotaString(item['name']),
                key: baotaString(item['key']),
                value: baotaInt(item['value']) ?? 0,
              ),
      ],
      logs: [
        if (rows is List)
          for (final item in rows)
            if (item is Map)
              BaotaWafLog.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }

  /// 有实际拦截记录的规则，用于概览展示。
  List<BaotaWafRuleStat> get activeRules =>
      rules.where((rule) => rule.value > 0).toList(growable: false);
}

/// 七日拦截趋势中的一个点；[count] 为 `null` 表示该日读取失败。
class BaotaWafTrendPoint {
  const BaotaWafTrendPoint({required this.date, required this.count});

  final DateTime date;
  final int? count;
}

class BaotaWafRuleStat {
  const BaotaWafRuleStat({
    required this.name,
    required this.key,
    required this.value,
  });

  final String name;
  final String key;
  final int value;
}

class BaotaWafLog {
  const BaotaWafLog({
    required this.time,
    required this.ip,
    required this.location,
    required this.method,
    required this.uri,
    required this.rule,
    required this.blockade,
    this.serverName = '',
    this.userAgent = '',
    this.incomingValue = '',
    this.risk = '',
    this.statusCode,
  });

  final String time;
  final String ip;
  final String location;
  final String method;
  final String uri;
  final String rule;
  final String blockade;
  final String serverName;
  final String userAgent;
  final String incomingValue;
  final String risk;
  final int? statusCode;

  factory BaotaWafLog.fromJson(Map<String, dynamic> json) {
    return BaotaWafLog(
      time: baotaFirstString(json, ['time_localtime', 'time']),
      ip: baotaFirstString(json, ['ip']),
      location: baotaFirstString(json, ['ip_country', 'ip_city']),
      method: baotaFirstString(json, ['type']),
      uri: baotaFirstString(json, ['uri']),
      rule: baotaFirstString(json, ['filter_rule', 'value_risk']),
      blockade: baotaFirstString(json, ['blockade']),
      serverName: baotaFirstString(json, ['server_name', 'siteName']),
      userAgent: baotaFirstString(json, ['user_agent']),
      incomingValue: baotaFirstString(json, ['incoming_value']),
      risk: baotaFirstString(json, ['value_risk']),
      statusCode: baotaInt(json['status']),
    );
  }
}

/// 一页 WAF 拦截记录。
class BaotaWafLogPage {
  const BaotaWafLogPage({
    required this.logs,
    required this.total,
    required this.page,
    required this.hasMore,
    this.reportedTotal,
  });

  final List<BaotaWafLog> logs;
  final int total;
  final int page;
  final bool hasMore;

  /// 面板明确返回的总数；`null` 表示响应里没有总数，[total] 只是按
  /// 当前页行数估算，不能用于趋势统计。
  final int? reportedTotal;

  factory BaotaWafLogPage.fromJson(
    Map<String, dynamic> json, {
    int page = 1,
    int limit = 20,
  }) {
    final payload = json['msg'] is Map
        ? Map<String, dynamic>.from(json['msg'] as Map)
        : json;
    final rawRows = payload['data'] ?? payload['list'];
    final rows = [
      if (rawRows is List)
        for (final item in rawRows)
          if (item is Map)
            BaotaWafLog.fromJson(Map<String, dynamic>.from(item)),
    ];
    final parsedTotal =
        baotaInt(payload['total']) ??
        baotaInt(payload['count']) ??
        _parseTotal(payload['page']);
    final total = parsedTotal ?? ((page - 1) * limit + rows.length);
    return BaotaWafLogPage(
      logs: rows,
      total: total,
      page: page,
      hasMore: parsedTotal == null
          ? rows.length >= limit
          : parsedTotal > page * limit,
      reportedTotal: parsedTotal,
    );
  }

  static int? _parseTotal(Object? pageHtml) {
    final text = pageHtml?.toString() ?? '';
    if (text.isEmpty) return null;
    // 面板的 `page` 字段是 HTML 分页条；它不是标签名（如 `<div>`），
    // 冒号后的数字才是分页控件里的页码。
    final count = RegExp(r'Pcount(?!\s*:)[^0-9]*(\d+)').firstMatch(text);
    if (count != null) return int.tryParse(count.group(1)!);
    final chinese = RegExp(r'(\d+)\s*条').firstMatch(text);
    return chinese == null ? null : int.tryParse(chinese.group(1)!);
  }
}

/// WAF 设置页使用的规则配置。
class BaotaWafConfig {
  const BaotaWafConfig({
    required this.enabled,
    required this.logEnabled,
    required this.rules,
    required this.raw,
  });

  final bool enabled;
  final bool logEnabled;
  final List<BaotaWafRuleSetting> rules;
  final Map<String, dynamic> raw;

  factory BaotaWafConfig.fromJson(Map<String, dynamic> json) {
    const keys = [
      'scan',
      'cc',
      'user-agent',
      'get',
      'post',
      'cookie',
      'drop_abroad',
      'drop_china',
      'sql_injection',
      'xss_injection',
      'rce_injection',
      'file_upload',
      'other_rule',
    ];
    return BaotaWafConfig(
      enabled: baotaBool(json['open']) ?? false,
      logEnabled: baotaBool(json['log']) ?? false,
      rules: [
        for (final key in keys)
          if (json[key] is Map)
            BaotaWafRuleSetting.fromJson(
              key,
              Map<String, dynamic>.from(json[key] as Map),
            ),
      ],
      raw: Map<String, dynamic>.from(json),
    );
  }
}

class BaotaWafRuleSetting {
  const BaotaWafRuleSetting({
    required this.key,
    required this.description,
    required this.enabled,
    required this.statusCode,
  });

  final String key;
  final String description;
  final bool enabled;
  final int? statusCode;

  factory BaotaWafRuleSetting.fromJson(String key, Map<String, dynamic> json) {
    return BaotaWafRuleSetting(
      key: key,
      description: baotaString(json['ps']),
      enabled: baotaBool(json['open']) ?? false,
      statusCode: baotaInt(json['status']),
    );
  }
}
