import '../dto/website/website_detail_dto.dart';
import '../dto/website/website_dto.dart';
import '../dto/website/website_https_dto.dart';
import '../dto/website/website_ssl_dto.dart';

/// 宝塔站点响应 → 应用统一的网站 DTO。
///
/// 字段差异集中在这里处理，页面只消费 [WebsiteDto]/[WebsiteDetailDto]。
class BaotaWebsiteMapper {
  const BaotaWebsiteMapper._();

  static WebsiteDto toWebsite(Map<String, dynamic> row) {
    final domain = _domainOf(row);
    final phpVersion = _str(row['php_version']);
    final projectType = _str(row['project_type']).toLowerCase();
    final proxy = row['proxy'] == true;
    final isStatic =
        phpVersion.contains('静态') ||
        phpVersion.toLowerCase().contains('static') ||
        phpVersion == '00';
    final isPhp = projectType == 'php' || RegExp(r'^\d+$').hasMatch(phpVersion);
    final type = proxy && !isPhp
        ? 'proxy'
        : (isStatic ? 'static' : (isPhp ? 'deployment' : 'static'));
    final rawStatus = _str(row['status']);
    final status = rawStatus == '1'
        ? 'Running'
        : (rawStatus == '0' ? 'Stopped' : rawStatus);
    final sslCode = _int(row['ssl']);
    final addTime = _isoTime(_str(row['addtime']));
    final expire = _expireDate(_str(row['edate']));

    return WebsiteDto(
      id: _int(row['id']),
      primaryDomain: domain,
      status: status,
      type: type,
      protocol: sslCode >= 1 ? 'https' : 'http',
      expireDate: expire,
      sslExpireDate: '',
      remark: _str(row['ps']),
      createdAt: addTime,
      updatedAt: addTime,
      siteDir: _str(row['path']),
      sitePath: _str(row['path']),
      runtimeName: isStatic
          ? '静态'
          : (isPhp && phpVersion.isNotEmpty ? 'PHP $phpVersion' : ''),
      websiteRuntimeType: isStatic ? 'static' : (isPhp ? 'php' : ''),
      dbID: 0,
      dbType: '',
    );
  }

  static WebsiteDetailDto toDetail(
    WebsiteDto website, {
    Map<String, dynamic>? domainsJson,
    Map<String, dynamic>? sslJson,
    String logBasePath = '',
  }) {
    final domains = <WebsiteDomainDto>[];
    final rawDomains = domainsJson?['domains'];
    if (rawDomains is List) {
      for (final item in rawDomains) {
        if (item is! Map) continue;
        final name = _str(item['name']);
        if (name.isEmpty) continue;
        domains.add(
          WebsiteDomainDto(
            id: domainKey(name),
            domain: name,
            port: website.protocol == 'https' ? 443 : 80,
            ssl: item['apply_ssl'] == 1 || website.protocol == 'https',
          ),
        );
      }
    }

    final base = logBasePath.trim();
    final accessPath = base.isEmpty
        ? ''
        : '${base.endsWith('/') ? base : '$base/'}${website.primaryDomain}.log';
    final errorPath = base.isEmpty
        ? ''
        : '${base.endsWith('/') ? base : '$base/'}${website.primaryDomain}.error.log';

    return WebsiteDetailDto(
      website: website,
      alias: website.primaryDomain,
      errorLogPath: errorPath,
      accessLogPath: accessPath,
      webSiteGroupId: 0,
      webSiteSSLId: sslFromJson(sslJson)?.id ?? 0,
      ipv6: false,
      accessLog: accessPath.isNotEmpty,
      errorLog: errorPath.isNotEmpty,
      defaultServer: false,
      favorite: false,
      domains: domains,
      ssl: sslFromJson(sslJson),
    );
  }

  static WebsiteSslDto? sslFromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return null;
    final enabled =
        json['status'] == true ||
        json['status'] == 1 ||
        json['status'] == 'true';
    final key = json['key'];
    if (!enabled && (key == false || key == null || '$key'.isEmpty)) {
      return null;
    }
    final domains = json['domain'];
    var primaryDomain = '';
    if (domains is List && domains.isNotEmpty) {
      final first = domains.first;
      if (first is Map) primaryDomain = _str(first['name']);
    }
    final type = _str(json['type']);
    final provider = switch (type) {
      '1' => "Let's Encrypt",
      '2' => 'DNS',
      '3' => '自签证书',
      '4' => '自定义证书',
      _ => type,
    };
    return WebsiteSslDto(
      id: _int(json['oid']),
      primaryDomain: primaryDomain,
      provider: provider,
      type: type,
      status: enabled ? 'Ready' : 'Pending',
      expireDate: _sslExpire(json),
      acmeAccountId: 0,
    );
  }

  static WebsiteHttpsDto toHttps(
    WebsiteDto website,
    Map<String, dynamic>? sslJson,
  ) {
    final ssl = sslFromJson(sslJson);
    final tls = sslJson?['tls_versions'];
    final protocols = <String>[
      if (tls is Map && tls['TLSv1'] == true) 'TLSv1',
      if (tls is Map && tls['TLSv1.1'] == true) 'TLSv1.1',
      if (tls is Map && tls['TLSv1.2'] == true) 'TLSv1.2',
      if (tls is Map && tls['TLSv1.3'] == true) 'TLSv1.3',
    ];
    return WebsiteHttpsDto(
      enable: ssl != null,
      httpConfig: '',
      ssl: ssl,
      sslProtocol: protocols,
      algorithm: '',
      hsts: false,
      hstsIncludeSubDomains: false,
      httpsPort: '443',
      http3: false,
    );
  }

  /// 域名在 UI 里用 int id 标识；宝塔域名没有数字 id，这里用稳定哈希。
  static int domainKey(String domain) {
    var hash = 0x811c9dc5;
    for (final code in domain.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  static List<String> logLines(dynamic payload) {
    final text = switch (payload) {
      String value => value,
      Map map =>
        _str(map['data']).isNotEmpty
            ? _str(map['data'])
            : (_str(map['content']).isNotEmpty
                  ? _str(map['content'])
                  : _str(map['msg'])),
      _ => '',
    };
    if (text.isEmpty) return const [];
    return text
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList(growable: false);
  }

  static String logPathFrom(dynamic payload) {
    if (payload is String) return payload.trim();
    if (payload is Map) {
      return _str(payload['path'] ?? payload['data'] ?? payload['msg']);
    }
    return '';
  }

  static String _domainOf(Map<String, dynamic> row) {
    final name = _str(row['name']);
    if (name.isNotEmpty) return name;
    final rname = _str(row['rname']);
    if (rname.isNotEmpty) return rname;
    return _str(row['domain']);
  }

  static String _isoTime(String value) {
    if (value.isEmpty) return '';
    final trimmed = value.trim();
    if (trimmed.contains('T')) return trimmed;
    return trimmed.replaceFirst(' ', 'T');
  }

  static String _expireDate(String value) {
    if (value.isEmpty || value.startsWith('0000-00-00')) return '';
    return _isoTime(value);
  }

  static String _sslExpire(Map<String, dynamic> json) {
    final direct = _str(json['endtime'] ?? json['notAfter'] ?? json['expire']);
    if (direct.isNotEmpty && direct != '0') {
      final parsed = int.tryParse(direct);
      if (parsed != null && parsed > 0) {
        return DateTime.fromMillisecondsSinceEpoch(
          parsed * 1000,
        ).toIso8601String();
      }
      return direct;
    }
    final certData = json['cert_data'];
    if (certData is Map) {
      final notAfter = _str(certData['notAfter'] ?? certData['not_after']);
      if (notAfter.isNotEmpty) return notAfter;
    }
    return '';
  }

  static String _str(Object? value) => value?.toString().trim() ?? '';

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }
}
