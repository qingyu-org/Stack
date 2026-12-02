import 'dart:convert';

import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_waf_dtos.dart';
import '../baota_api.dart';

/// 宝塔 Nginx 防火墙（`btwaf`）只读接口。
///
/// 企业版/专业版通常内置该插件；基础版或未安装时接口会返回失败，
/// 这里统一转成 `null`，由 UI 决定是否展示 WAF 入口。
class BaotaWafApi {
  const BaotaWafApi(this._api);

  final BaotaApi _api;

  static const pluginName = 'btwaf';

  Future<BaotaWafOverview?> getOverview() async {
    try {
      final config = await _map('get_config');
      final total = await _map('get_total');
      final logs = await _map('get_safe_logs_sql', {'p': 1, 'limit': 5});
      return BaotaWafOverview.fromJson(
        config: config,
        total: total,
        logs: logs,
      );
    } on AppNetworkException {
      // 基础版/未安装插件时面板返回业务失败，统一按“不可用”处理。
      return null;
    } on BaotaException {
      return null;
    }
  }

  /// 插件是否已安装：`get_config` 能返回对象即视为已安装。
  Future<bool> isInstalled() async {
    try {
      final data = await _map('get_config');
      return data.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> _map(
    String method, [
    Map<String, Object?> params = const {},
  ]) async {
    final data = await _api.pluginAction(pluginName, method, params);
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String) {
      // 部分插件方法直接返回 JSON 字符串。
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } on FormatException {
        // 落到下面的格式异常。
      }
    }
    throw ApiFormatException('宝塔防火墙接口 $method 返回格式异常');
  }
}
