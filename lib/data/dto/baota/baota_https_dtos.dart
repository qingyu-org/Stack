import 'baota_parsing.dart';

/// 面板全局 HTTPS 设置（`get_https_settings`）。
class BaotaHttpsSettings {
  const BaotaHttpsSettings({
    this.strictMode = false,
    this.strictModeKnown = true,
    this.globalRedirect = false,
    this.globalRedirectKnown = true,
  });

  /// 严格 HTTPS：默认站点启用 SSL 与 HSTS。
  final bool strictMode;

  /// 是否成功读取到严格模式状态。
  final bool strictModeKnown;

  /// 全局 HTTP → HTTPS 跳转。
  final bool globalRedirect;

  /// 是否成功读取到全局跳转状态。
  ///
  /// 老版本面板只能通过 `get_https_mode` 读取严格模式，此时全局跳转是未知
  /// 状态，界面必须禁用该开关，不能把未知当成“关闭”。
  final bool globalRedirectKnown;

  factory BaotaHttpsSettings.fromJson(Object? value) {
    Object? current = value;
    for (var depth = 0; depth < 3 && current is Map; depth++) {
      final map = Map<String, dynamic>.from(current);
      final data = map['data'] ?? map['msg'];
      if (data is Map) {
        current = data;
        continue;
      }
      break;
    }
    if (current is! Map) {
      return const BaotaHttpsSettings(
        strictModeKnown: false,
        globalRedirectKnown: false,
      );
    }
    final map = Map<String, dynamic>.from(current);
    final strict = _tryFlag(
      map['https_mode'] ?? map['strict_mode'] ?? map['mode'],
    );
    final redirect = _tryFlag(
      map['http2https'] ?? map['global_http2https'] ?? map['redirect'],
    );
    return BaotaHttpsSettings(
      strictMode: strict ?? false,
      strictModeKnown: strict != null,
      globalRedirect: redirect ?? false,
      globalRedirectKnown: redirect != null,
    );
  }

  /// 只有能明确解析成开关值的响应才算“已知”；null、空串、对象等保持未知。
  static bool? _tryFlag(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (const {'1', 'true', 'yes', 'strict', 'on'}.contains(normalized)) {
        return true;
      }
      if (const {'0', 'false', 'no', 'loose', 'off'}.contains(normalized)) {
        return false;
      }
    }
    return null;
  }
}
