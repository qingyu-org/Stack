import 'dart:convert';

import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../baota_api.dart';

/// 插件方法分发：`/plugin?action=a&name=<plugin>&s=<method>`。
///
/// 只把“插件/方法不存在”归一为 [BaotaPluginUnavailable]；网络、鉴权、服务器
/// 错误继续向上抛出，避免把面板故障误判成插件不可用。
///
/// 面板对部分方法（未安装的插件、未配置的列表）会直接回一个空 body，这在
/// 插件分发里既可能表示“插件不可用”，也可能只是“暂无数据”，因此：
/// - 必须拿到数据的调用照旧抛 [BaotaPluginUnavailable]；
/// - 读列表类调用把第三个参数 `optional` 传 `true`，空响应视为 `null` 交给
///   调用方兜底。
class BaotaPluginCall {
  const BaotaPluginCall(this._api, this.pluginName);

  final BaotaApi _api;
  final String pluginName;

  Future<dynamic> raw(
    String method, [
    Map<String, Object?> params = const {},
    bool optional = false,
  ]) async {
    // 插件分发的“没配置 = 空 body”是常态：让客户端先把空响应当 null，
    // 只有必须拿到数据、且不是空响应导致的格式错误才算插件不可用。
    final allowEmpty = optional || _toleratesEmptyResponse(method);
    try {
      final data = await _api.pluginAction(
        pluginName,
        method,
        params,
        allowEmpty,
      );
      // 空响应在允许兜底的调用里直接当作“没有数据”。
      if (data == null && allowEmpty) return null;
      // 插件分发里 status=false 是插件方法的返回值（例如 Fail2ban 服务未启动），
      // 不是接口失败；交给调用方按各自字段解析。
      if (data is Map) {
        _checkUnavailable(method, Map<String, dynamic>.from(data));
      }
      return _decode(data);
    } on BaotaException catch (error) {
      if (error.kind == BaotaFailureKind.unsupported ||
          isUnavailableMessage(error.rawMessage ?? error.message)) {
        throw const BaotaPluginUnavailable();
      }
      rethrow;
    } on ApiBusinessException catch (error) {
      if (isUnavailableMessage(error.message)) {
        throw const BaotaPluginUnavailable();
      }
      rethrow;
    } on ApiFormatException catch (error) {
      if (isEmptyResponseMessage(error.message)) {
        if (optional) return null;
        throw const BaotaPluginUnavailable();
      }
      rethrow;
    }
  }

  /// 必须拿到数据的列表类调用是否接受空响应（拿到 `null` 由调用方兜底）。
  ///
  /// 面板对“未配置”的列表（例如 Fail2ban 的白/黑名单）直接回空 body，
  /// 这类方法需要区分“没数据”和“插件没装”。
  bool _toleratesEmptyResponse(String method) =>
      pluginName == 'fail2ban' &&
      const {'get_white_ip', 'get_black_list'}.contains(method);

  Future<Map<String, dynamic>> map(
    String method, [
    Map<String, Object?> params = const {},
    bool optional = false,
  ]) async {
    final data = await raw(method, params, optional);
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      _checkUnavailable(method, map);
      return map;
    }
    if (data == null && optional) return const {};
    throw ApiFormatException('宝塔插件 $pluginName 接口 $method 返回格式异常');
  }

  Future<Object?> decoded(
    String method, [
    Map<String, Object?> params = const {},
    bool optional = false,
  ]) async {
    final data = await raw(method, params, optional);
    if (data is Map) {
      _checkUnavailable(method, Map<String, dynamic>.from(data));
    }
    return data;
  }

  static Object? _decode(Object? data) {
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          return jsonDecode(trimmed);
        } on FormatException {
          return data;
        }
      }
    }
    return data;
  }

  void _checkUnavailable(String method, Map<String, dynamic> data) {
    final status = data['status'];
    final failed = status == false || status == 'false' || status == 0;
    if (!failed) return;
    final message = data['msg']?.toString() ?? '';
    if (isUnavailableMessage(message)) {
      throw const BaotaPluginUnavailable();
    }
  }

  static bool isUnavailableMessage(String message) {
    final text = message.toLowerCase();
    return text.contains('找不到') ||
        text.contains('不存在') ||
        text.contains('未安装') ||
        text.contains('not found') ||
        text.contains('not install') ||
        text.contains('no such') ||
        (text.contains('插件') && text.contains('不存在'));
  }

  /// 面板对 `/plugin` 方法分发返回了空响应：方法没有落到任何插件处理逻辑上。
  static bool isEmptyResponseMessage(String message) {
    return message.contains('返回空响应') || message.contains('返回空数据');
  }

  /// 写操作：`status: false` 视为业务失败并抛出面板消息。
  static void ensureOk(Map<String, dynamic> data, String method) {
    final status = data['status'];
    final failed = status == false || status == 'false' || status == 0;
    if (!failed) return;
    final message = data['msg']?.toString().trim() ?? '';
    throw ApiBusinessException(
      400,
      message.isEmpty ? '宝塔插件接口 $method 调用失败' : message,
    );
  }
}

/// 插件未安装或当前面板版本不支持该插件方法。
class BaotaPluginUnavailable implements Exception {
  const BaotaPluginUnavailable();

  @override
  String toString() => '插件未安装或当前面板不支持该接口';
}
