import 'baota_parsing.dart';

/// 宝塔站点重定向规则。
class BaotaRedirectRule {
  const BaotaRedirectRule({
    required this.siteName,
    required this.name,
    required this.targetUrl,
    this.path = '/',
    this.domains = const [],
    this.permanent = false,
    this.keepPath = false,
    this.mode = 'path',
    this.type = 0,
  });

  final String siteName;
  final String name;
  final String targetUrl;
  final String path;
  final List<String> domains;

  /// 面板 `type=1` 表示 301 永久重定向，`0` 表示 302。
  final bool permanent;
  final bool keepPath;

  /// `path` 或 `domain`。
  final String mode;
  final int type;

  factory BaotaRedirectRule.fromJson(Map<String, dynamic> json) {
    final rawDomains = json['redirectdomain'];
    final path = baotaFirstString(json, ['redirectpath', 'path']);
    return BaotaRedirectRule(
      siteName: baotaFirstString(json, ['sitename', 'siteName']),
      name: baotaFirstString(json, ['redirectname', 'name']),
      targetUrl: baotaFirstString(json, ['tourl', 'targetUrl']),
      path: path.isEmpty ? '/' : path,
      domains: rawDomains is List
          ? [for (final item in rawDomains) '$item']
          : const [],
      permanent: baotaFirstInt(json, ['type']) == 1,
      keepPath: baotaFirstInt(json, ['holdpath']) == 1,
      mode: baotaFirstString(json, ['domainorpath', 'mode']).isEmpty
          ? 'path'
          : baotaFirstString(json, ['domainorpath', 'mode']),
      type: baotaFirstInt(json, ['type']) ?? 0,
    );
  }

  static List<BaotaRedirectRule> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaRedirectRule.fromJson(item),
  ];
}

/// 宝塔站点反向代理规则。
class BaotaProxyRule {
  const BaotaProxyRule({
    required this.siteName,
    required this.name,
    required this.path,
    required this.targetUrl,
    this.enabled = true,
    this.cache = false,
    this.cacheTime = 0,
    this.domain = '',
  });

  final String siteName;
  final String name;
  final String path;
  final String targetUrl;
  final bool enabled;
  final bool cache;
  final int cacheTime;
  final String domain;

  factory BaotaProxyRule.fromJson(Map<String, dynamic> json) {
    final path = baotaFirstString(json, ['proxydir', 'path']);
    return BaotaProxyRule(
      siteName: baotaFirstString(json, ['sitename', 'siteName']),
      name: baotaFirstString(json, ['proxyname', 'name']),
      path: path.isEmpty ? '/' : path,
      targetUrl: baotaFirstString(json, ['proxysite', 'targetUrl']),
      enabled: baotaFirstInt(json, ['type']) != 0,
      cache: baotaFirstInt(json, ['cache']) == 1,
      cacheTime: baotaFirstInt(json, ['cachetime']) ?? 0,
      domain: baotaFirstString(json, ['todomain', 'domain']),
    );
  }

  static List<BaotaProxyRule> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaProxyRule.fromJson(item),
  ];
}
