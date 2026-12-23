import 'baota_parsing.dart';

int _intOf(Object? value) => baotaInt(value) ?? 0;

class BaotaFail2banRule {
  const BaotaFail2banRule({
    required this.mode,
    required this.enabled,
    required this.maxRetry,
    required this.findTime,
    required this.banTime,
    required this.port,
    required this.dir,
    required this.cdnProvide,
    required this.zoneId,
    required this.isSite,
  });

  final String mode;
  final bool enabled;
  final int maxRetry;
  final int findTime;
  final int banTime;
  final String port;
  final String dir;
  final String cdnProvide;
  final String zoneId;
  final bool isSite;

  factory BaotaFail2banRule.fromJson(
    Map<String, dynamic> json, {
    required bool isSite,
  }) {
    return BaotaFail2banRule(
      mode: baotaFirstString(json, ['mode', 'name']),
      enabled: baotaBool(json['act']) ?? false,
      maxRetry: _intOf(json['maxretry'] ?? json['max_retry']),
      findTime: _intOf(json['findtime'] ?? json['find_time']),
      banTime: _intOf(json['bantime'] ?? json['ban_time']),
      port: baotaFirstString(json, ['port']),
      dir: baotaFirstString(json, ['dir']),
      cdnProvide: baotaFirstString(json, ['cdn_provide']),
      zoneId: baotaFirstString(json, ['zone_id']),
      isSite: isSite,
    );
  }
}

/// Fail2ban 插件允许创建/编辑的服务防护类型。
class BaotaFail2banMode {
  const BaotaFail2banMode({required this.service, required this.port});

  final String service;
  final String port;
}

/// Fail2ban 插件通过 `get_mode_list` 返回的可选模式。
class BaotaFail2banModeList {
  const BaotaFail2banModeList({required this.server, required this.site});

  final List<BaotaFail2banMode> server;
  final List<String> site;

  /// 插件版本较旧、没有 `get_mode_list` 方法时使用的兜底列表。
  static const fallbackServer = [
    BaotaFail2banMode(service: 'sshd', port: '22'),
    BaotaFail2banMode(service: 'mysql', port: '3306'),
    BaotaFail2banMode(service: 'dovecot', port: '110,143,993,995'),
    BaotaFail2banMode(service: 'postfix', port: '25,465,587'),
    BaotaFail2banMode(service: 'ftpd', port: '21'),
  ];

  static const fallback = BaotaFail2banModeList(
    server: fallbackServer,
    site: ['site-cc', 'site-scan'],
  );

  /// 服务未显式给出端口时，按宝塔插件支持的默认端口补齐。
  static String defaultPortFor(String service) {
    for (final mode in fallbackServer) {
      if (mode.service == service) return mode.port;
    }
    return '';
  }

  factory BaotaFail2banModeList.fromJson(Map<String, dynamic> json) {
    var raw = json;
    for (final key in ['data', 'msg']) {
      final value = raw[key];
      if (value is Map &&
          (value.containsKey('server') || value.containsKey('site'))) {
        raw = Map<String, dynamic>.from(value);
        break;
      }
    }

    final server = <BaotaFail2banMode>[];
    final rawServer = raw['server'];
    if (rawServer is List) {
      for (final item in rawServer) {
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final service = baotaFirstString(map, ['service', 'mode', 'name']);
          if (service.isEmpty) continue;
          final port = baotaFirstString(map, ['port']);
          server.add(
            BaotaFail2banMode(
              service: service,
              port: port.isEmpty ? defaultPortFor(service) : port,
            ),
          );
        } else if (item is String && item.trim().isNotEmpty) {
          final service = item.trim();
          server.add(
            BaotaFail2banMode(
              service: service,
              port: defaultPortFor(service),
            ),
          );
        }
      }
    }

    final rawSite = raw['site'];
    final site = <String>[];
    if (rawSite is List) {
      for (final item in rawSite) {
        if (item == null) continue;
        final value = '$item'.trim();
        if (value.isNotEmpty) site.add(value);
      }
    }
    return BaotaFail2banModeList(server: server, site: site);
  }
}

class BaotaFail2banAntiInfo {
  const BaotaFail2banAntiInfo({required this.server, required this.site});

  final List<BaotaFail2banRule> server;
  final List<BaotaFail2banRule> site;

  factory BaotaFail2banAntiInfo.fromJson(Map<String, dynamic> json) {
    var raw = json;
    for (final key in ['data', 'msg']) {
      final value = raw[key];
      if (value is Map &&
          (value.containsKey('server') || value.containsKey('site'))) {
        raw = Map<String, dynamic>.from(value);
        break;
      }
    }
    List<BaotaFail2banRule> parse(Object? value, {required bool isSite}) {
      final list = value is List ? value : const [];
      return [
        for (final item in list)
          if (item is Map)
            BaotaFail2banRule.fromJson(
              Map<String, dynamic>.from(item),
              isSite: isSite,
            ),
      ];
    }

    return BaotaFail2banAntiInfo(
      server: parse(raw['server'], isSite: false),
      site: parse(raw['site'], isSite: true),
    );
  }
}

class BaotaFail2banRuleStatus {
  const BaotaFail2banRuleStatus({
    required this.available,
    required this.message,
    required this.currentlyFailed,
    required this.totalFailed,
    required this.currentlyBanned,
    required this.totalBanned,
    required this.bannedIps,
  });

  final bool available;
  final String message;
  final int currentlyFailed;
  final int totalFailed;
  final int currentlyBanned;
  final int totalBanned;
  final List<String> bannedIps;

  factory BaotaFail2banRuleStatus.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final failed = status == false || status == 'false' || status == 0;
    if (failed) {
      return BaotaFail2banRuleStatus(
        available: false,
        message: json['msg']?.toString().trim() ?? '',
        currentlyFailed: 0,
        totalFailed: 0,
        currentlyBanned: 0,
        totalBanned: 0,
        bannedIps: const [],
      );
    }
    final raw = json['msg'] is Map
        ? Map<String, dynamic>.from(json['msg'] as Map)
        : json;
    final rawIps = raw['banned_ip_list'];
    final ips = rawIps is List
        ? rawIps.map((item) => '$item'.trim()).where((item) => item.isNotEmpty)
        : '${rawIps ?? ''}'
              .split(RegExp(r'\s+'))
              .where((item) => item.isNotEmpty);
    return BaotaFail2banRuleStatus(
      available: true,
      message: '',
      currentlyFailed: _intOf(raw['currently_failed']),
      totalFailed: _intOf(raw['total_failed']),
      currentlyBanned: _intOf(raw['currently_banned']),
      totalBanned: _intOf(raw['total_banned']),
      bannedIps: ips.toList(growable: false),
    );
  }
}
