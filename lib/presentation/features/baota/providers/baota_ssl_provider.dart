import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/baota_client_provider.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/baota/baota_website_mapper.dart';

/// 宝塔站点 `GetSSL` 响应中界面需要的字段。
class BaotaSiteSslSnapshot {
  const BaotaSiteSslSnapshot({
    required this.enabled,
    required this.httpToHttps,
    required this.type,
    required this.provider,
    required this.expireDate,
    required this.domains,
    required this.tlsVersions,
  });

  final bool enabled;
  final bool httpToHttps;

  /// 面板证书类型：`1` Let's Encrypt、`2` DNS、`3` 自签、`4` 自定义。
  final String type;
  final String provider;
  final String expireDate;
  final List<String> domains;
  final List<String> tlsVersions;

  factory BaotaSiteSslSnapshot.fromJson(Map<String, dynamic> json) {
    final enabled = _flag(json['status']);
    final ssl = BaotaWebsiteMapper.sslFromJson(json);
    final domains = <String>[];
    final rawDomains = json['domain'];
    if (rawDomains is List) {
      for (final item in rawDomains) {
        if (item is! Map) continue;
        final name = '${item['name'] ?? ''}'.trim();
        if (name.isNotEmpty) domains.add(name);
      }
    }
    final tlsVersions = <String>[];
    final rawProtocols = json['tls_versions'];
    if (rawProtocols is Map) {
      for (final version in const ['TLSv1', 'TLSv1.1', 'TLSv1.2', 'TLSv1.3']) {
        if (_flag(rawProtocols[version])) tlsVersions.add(version);
      }
    }
    return BaotaSiteSslSnapshot(
      enabled: enabled,
      httpToHttps: _flag(json['httpTohttps']) || _flag(json['httpToHttps']),
      type: enabled ? '${json['type'] ?? ''}'.trim() : '',
      provider: enabled ? (ssl?.provider ?? '') : '',
      expireDate: enabled ? (ssl?.expireDate ?? '') : '',
      domains: domains,
      tlsVersions: enabled ? tlsVersions : const [],
    );
  }

  static bool _flag(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = '$value'.trim().toLowerCase();
    return text == 'true' || text == '1';
  }
}

typedef BaotaSiteSslKey = ({int serverId, String siteName});

/// 站点 HTTPS 证书状态；每次部署/关闭/切换跳转后由页面 invalidate。
final baotaSiteSslProvider = FutureProvider.autoDispose
    .family<BaotaSiteSslSnapshot, BaotaSiteSslKey>((ref, key) async {
      final client = await ref.watch(baotaClientProvider(key.serverId).future);
      final json = await BaotaApi(client).getSiteSsl(key.siteName);
      return BaotaSiteSslSnapshot.fromJson(json);
    });
