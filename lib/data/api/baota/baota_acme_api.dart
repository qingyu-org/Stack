import 'dart:convert';

import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_extra_dtos.dart';

/// 宝塔 ACME（Let's Encrypt 等）证书接口（`/acme`）。
class BaotaAcmeApi {
  const BaotaAcmeApi(this._client);

  final BaotaClient _client;

  static const _route = '/acme';

  Future<List<BaotaAcmeOrder>> getOrders() async {
    final data = await _client.post(_route, {'action': 'get_orders'});
    final rows = data is Map
        ? data['msg'] ?? data['data'] ?? data['orders']
        : data;
    if (rows is! List) return const [];
    return [
      for (final row in rows.whereType<Map>())
        BaotaAcmeOrder.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  Future<BaotaAcmeOrder?> getOrder(String index) async {
    final data = await _client.post(_route, {
      'action': 'get_order_find',
      'index': index,
    });
    if (data is! Map) return null;
    final payload = data['msg'] is Map
        ? Map<String, dynamic>.from(data['msg'] as Map)
        : Map<String, dynamic>.from(data);
    return BaotaAcmeOrder.fromJson(payload);
  }

  /// 创建证书订单。
  ///
  /// [authType] 为 `http`、`tls` 或 `dns`；HTTP/TLS 的 [authTo] 传站点
  /// 根目录，DNS 固定传 `dns`。
  Future<BaotaAcmeApplyResult> applyCert({
    required int siteId,
    required List<String> domains,
    required String authType,
    required String authTo,
    bool autoWildcard = false,
    String ca = '',
  }) async {
    final data = await _client.post(_route, {
      'action': 'apply_cert_api',
      'id': siteId,
      'domains': jsonEncode(domains),
      'auth_type': authType,
      'auth_to': authTo,
      if (autoWildcard) 'auto_wildcard': '1',
      if (ca.trim().isNotEmpty) 'ca': ca.trim(),
    }, true);
    if (data is! Map) {
      throw const FormatException('ACME 申请返回格式异常');
    }
    return BaotaAcmeApplyResult.fromJson(Map<String, dynamic>.from(data));
  }

  /// 完成 DNS 验证并签发证书。
  Future<void> applyDnsAuth(String index) async {
    await _client.post(_route, {
      'action': 'apply_dns_auth',
      'index': index,
    }, true);
  }

  /// 把 ACME 订单中的证书部署到站点。
  Future<void> deployToSite({
    required String index,
    required String siteName,
  }) async {
    await _client.post(_route, {
      'action': 'SetCertToSite',
      'index': index,
      'siteName': siteName,
    }, true);
  }

  Future<void> renew(String index) async {
    await _client.post(_route, {
      'action': 'renew_cert',
      'index': index,
    }, true);
  }

  Future<void> remove(String index) async {
    await _client.post(_route, {
      'action': 'remove_order',
      'index': index,
    }, true);
  }
}
