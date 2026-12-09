import 'dart:convert';

import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_extra_dtos.dart';

/// SSL DNS API 密钥配置（`/ssl/dnsapi/*`）。
///
/// 用于 ACME 的 DNS 验证。列出的配置包含服务商标识与备注，不展示或记录
/// 密钥内容；新增/修改时由用户提供面板要求的 JSON 参数。
class BaotaSslDnsApi {
  const BaotaSslDnsApi(this._client);

  final BaotaClient _client;

  static const basePath = '/ssl/dnsapi';

  Future<BaotaDnsCatalog> getCatalog() async {
    final data = await _client.post('$basePath/get_dns_data', {}, true);
    return BaotaDnsCatalog.fromJson(data);
  }

  Future<void> addConfig({
    required String dnsName,
    required String ps,
    required Map<String, dynamic> pdata,
  }) async {
    await _client.post('$basePath/add_dns_data', {
      'dns_name': dnsName,
      'ps': ps,
      'pdata': jsonEncode(pdata),
    }, true);
  }

  Future<void> updateConfig({
    required String dnsId,
    required String ps,
    Map<String, dynamic>? pdata,
  }) async {
    await _client.post('$basePath/upd_dns_data', {
      'dns_id': dnsId,
      'ps': ps,
      if (pdata != null) 'pdata': jsonEncode(pdata),
    }, true);
  }

  Future<void> deleteConfig(String dnsId) async {
    await _client.post('$basePath/del_dns_data', {'dns_id': dnsId}, true);
  }
}
