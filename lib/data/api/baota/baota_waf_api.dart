import 'dart:convert';

import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_waf_dtos.dart';
import '../baota_api.dart';

/// 宝塔 Nginx 防火墙（`btwaf`）只读接口。
///
/// 只有安装了防火墙插件并启用时才有数据。基础版/未安装时插件分发会返回
/// “找不到方法/插件不存在”等业务失败，这里统一转成 [BaotaWafUnavailable]；
/// 网络、鉴权、服务器错误仍向上抛出，避免把面板故障误判为“没有插件”。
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
    } on BaotaWafUnavailable {
      return null;
    }
  }

  /// 插件是否已安装：`get_config` 能返回非空对象即视为已安装。
  Future<bool> isInstalled() async {
    try {
      final data = await _map('get_config');
      return data.isNotEmpty;
    } on BaotaWafUnavailable {
      return false;
    }
  }

  Future<Map<String, dynamic>> _map(
    String method, [
    Map<String, Object?> params = const {},
  ]) async {
    final data = await _api.pluginAction(pluginName, method, params);
    if (data is Map) return _validated(method, Map<String, dynamic>.from(data));
    if (data is String) {
      // 部分插件方法直接返回 JSON 字符串。
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) {
          return _validated(method, Map<String, dynamic>.from(decoded));
        }
      } on FormatException {
        // 落到下面的格式异常。
      }
    }
    throw ApiFormatException('宝塔防火墙接口 $method 返回格式异常');
  }

  /// 插件不存在/方法不存在会返回 `{"status": false, "msg": "..."}`；
  /// 那是“插件不可用”，不是数据。其余含 `status` 字段的响应（如 WAF 配置里
  /// 的状态码）是正常数据，保持原样。
  Map<String, dynamic> _validated(String method, Map<String, dynamic> data) {
    final status = data['status'];
    final failed = status == false || status == 'false' || status == 0;
    if (!failed) return data;
    final message = data['msg']?.toString() ?? '';
    if (_isUnavailableMessage(message)) {
      throw const BaotaWafUnavailable();
    }
    throw ApiBusinessException(
      400,
      message.isEmpty ? '宝塔防火墙接口 $method 调用失败' : message,
    );
  }

  static bool _isUnavailableMessage(String message) {
    final text = message.toLowerCase();
    return text.contains('找不到') ||
        text.contains('不存在') ||
        text.contains('未安装') ||
        text.contains('not found') ||
        text.contains('not install') ||
        text.contains('no such');
  }
}

/// 插件未安装或方法不支持的信号，仅用于把 WAF 入口标记为不可用。
class BaotaWafUnavailable implements Exception {
  const BaotaWafUnavailable();
}
