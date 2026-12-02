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
  });

  final bool enabled;
  final bool logEnabled;

  /// 今日/统计周期内的拦截次数（面板 `get_total.total`）。
  final int totalBlocks;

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
    final logMap = rawLogs is Map
        ? Map<String, dynamic>.from(rawLogs)
        : const <String, dynamic>{};
    final rows = logMap['data'];
    return BaotaWafOverview(
      enabled: baotaBool(config['open']) ?? false,
      logEnabled: baotaBool(config['log']) ?? false,
      totalBlocks: baotaInt(total['total']) ?? 0,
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
  });

  final String time;
  final String ip;
  final String location;
  final String method;
  final String uri;
  final String rule;
  final String blockade;

  factory BaotaWafLog.fromJson(Map<String, dynamic> json) {
    return BaotaWafLog(
      time: baotaFirstString(json, ['time_localtime', 'time']),
      ip: baotaFirstString(json, ['ip']),
      location: baotaFirstString(json, ['ip_country', 'ip_city']),
      method: baotaFirstString(json, ['type']),
      uri: baotaFirstString(json, ['uri']),
      rule: baotaFirstString(json, ['filter_rule', 'value_risk']),
      blockade: baotaFirstString(json, ['blockade']),
    );
  }
}
