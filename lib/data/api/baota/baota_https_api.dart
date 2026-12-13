import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_https_dtos.dart';

/// 面板全局 HTTPS 设置。
///
/// 严格模式（HSTS）与全局跳转在面板里都是“切换”接口：调用一次就在开启和
/// 关闭之间翻转。为了在行为不同的面板版本上都能得到目标状态，调用时同时
/// 传入期望值；并且只在目标状态与当前状态不同时调用。
class BaotaHttpsApi {
  const BaotaHttpsApi(this._client);

  final BaotaClient _client;

  static const sitePath = '/site';

  /// 读取全局 HTTPS 设置。
  ///
  /// 面板以 `status:false` 表示业务失败；这种情况不能被当成“全部关闭”。
  /// 仅在接口明确不受支持时回退到 `get_https_mode`，其他错误直接抛给页面。
  Future<BaotaHttpsSettings> getSettings() async {
    try {
      final data = await _client.post(sitePath, {
        'action': 'get_https_settings',
      }, true);
      final map = _settingsMap(data);
      if (map == null) {
        throw const ApiFormatException('全局 HTTPS 设置返回格式异常');
      }
      return BaotaHttpsSettings.fromJson(map);
    } on ApiBusinessException catch (error) {
      if (!_isUnsupported(error.message)) rethrow;
    } on BaotaException catch (error) {
      if (error.kind != BaotaFailureKind.unsupported) rethrow;
    } on HttpException catch (error) {
      // 部分旧面板直接以 HTTP 404 表示接口不存在。
      if (error.statusCode != 404) rethrow;
    }
    // 老版本面板没有 get_https_settings，严格模式仍可通过 get_https_mode 读取。
    return BaotaHttpsSettings(
      strictMode: await getStrictMode(),
      globalRedirectKnown: false,
    );
  }

  /// `get_https_mode` 只返回严格模式布尔值。
  Future<bool> getStrictMode() async {
    final data = await _client.post(sitePath, {
      'action': 'get_https_mode',
    }, true);
    Object? value = data;
    if (value is Map) {
      value = value['data'] ?? value['msg'] ?? value['https_mode'] ?? value['mode'];
    }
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
    throw const ApiFormatException('全局 HTTPS 模式返回格式异常');
  }

  Future<void> setStrictMode(bool enabled) async {
    await _client.post(sitePath, {
      'action': 'set_https_mode',
      'status': enabled ? '1' : '0',
    }, true);
  }

  Future<void> setGlobalRedirect(bool enabled) async {
    await _client.post(sitePath, {
      'action': 'set_global_http2https',
      'status': enabled ? '1' : '0',
    }, true);
  }

  static Map<String, dynamic>? _settingsMap(Object? data) {
    Object? value = data;
    if (value is Map) {
      final map = Map<String, dynamic>.from(value);
      value = map['data'] ?? map['msg'];
    }
    if (value is! Map) return null;
    final map = Map<String, dynamic>.from(value);
    const keys = {
      'https_mode',
      'strict_mode',
      'mode',
      'http2https',
      'global_http2https',
      'redirect',
    };
    return keys.any(map.containsKey) ? map : null;
  }

  static bool _isUnsupported(String message) {
    final text = message.toLowerCase();
    return text.contains('不支持') ||
        text.contains('not support') ||
        text.contains('not found') ||
        text.contains('不存在');
  }
}
