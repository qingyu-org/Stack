import 'dart:convert';

import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_waf_dtos.dart';
import '../baota_api.dart';

/// 宝塔 Nginx 防火墙（`btwaf`）接口。
///
/// 只有安装了防火墙插件并启用时才有数据。基础版/未安装时插件分发会返回
/// “找不到方法/插件不存在”等业务失败，这里统一转成 [BaotaWafUnavailable]；
/// 网络、鉴权、服务器错误仍向上抛出，避免把面板故障误判为“没有插件”。
///
/// 拦截记录优先走新版 `.json` 模型路由（支持分页/搜索），旧插件没有该
/// 路由时再回退到 `get_safe_logs_sql`。
class BaotaWafApi {
  const BaotaWafApi(this._api);

  final BaotaApi _api;

  static const pluginName = 'btwaf';
  static const _attackLogRoute = '/btwaf/attack_report_log.json';

  Future<BaotaWafOverview?> getOverview() async {
    try {
      final results = await Future.wait([
        _map('get_config'),
        _map('get_total'),
      ]);
      final config = results[0];
      final total = results[1];
      Map<String, dynamic> logs = const {};
      try {
        // 概览同时用于最新事件与攻击 IP 排行，读取一页即可，避免重复请求。
        logs = await _logsRaw(page: 1, limit: 50);
      } catch (_) {
        // 日志读取失败不应该让整个概览变成错误页。
      }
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

  Future<BaotaWafConfig> getConfig() async {
    return BaotaWafConfig.fromJson(await _map('get_config'));
  }

  /// 调用只读插件方法；返回值保持原始结构，交给列表页做宽容解析。
  Future<Object?> callMethod(
    String method, [
    Map<String, Object?> params = const {},
  ]) {
    return _api.pluginAction(pluginName, method, params);
  }

  /// 调用 `.json` 模型路由。
  Future<Object?> callRoute(
    String route, [
    Map<String, Object?> params = const {},
  ]) {
    return _api.postRoute(route, params);
  }

  Future<BaotaWafLogPage> getLogs({
    int page = 1,
    int limit = 20,
    String keyword = '',
    String startTime = '',
    String endTime = '',
  }) async {
    final data = await _logsRaw(
      page: page,
      limit: limit,
      keyword: keyword,
      startTime: startTime,
      endTime: endTime,
    );
    return BaotaWafLogPage.fromJson(data, page: page, limit: limit);
  }

  /// 开关是“切换”语义，所以先读一次当前配置，只有目标状态不同才调用，
  /// 避免网络重试或重复点击把开关又切回去。
  Future<void> setEnabled(bool enabled) async {
    final config = await getConfig();
    if (config.enabled == enabled) return;
    await _map('set_open');
  }

  Future<void> setLogEnabled(bool enabled) async {
    final config = await getConfig();
    if (config.logEnabled == enabled) return;
    await _map('set_obj_open', {'obj': 'log'});
  }

  Future<void> setRuleEnabled(String key, bool enabled) async {
    final config = await getConfig();
    final current = config.rules
        .where((rule) => rule.key == key)
        .map((rule) => rule.enabled)
        .firstOrNull;
    if (current == null || current == enabled) return;
    await _map('set_obj_open', {'obj': key});
  }

  Future<void> setRuleStatus(String key, int statusCode) async {
    final config = await getConfig();
    final current = config.rules
        .where((rule) => rule.key == key)
        .map((rule) => rule.statusCode)
        .firstOrNull;
    if (current == statusCode) return;
    await _map('set_obj_status', {'obj': key, 'statusCode': statusCode});
  }

  Future<Map<String, dynamic>> _logsRaw({
    required int page,
    required int limit,
    String keyword = '',
    String startTime = '',
    String endTime = '',
  }) async {
    final params = <String, Object?>{
      'p': page,
      'limit': limit,
      if (keyword.trim().isNotEmpty) 'keyword': keyword.trim(),
      if (startTime.isNotEmpty) 'start_time': startTime,
      if (endTime.isNotEmpty) 'end_time': endTime,
    };
    try {
      return await _modelMap(_attackLogRoute, params);
    } on BaotaWafUnavailable {
      // 旧版插件没有 `.json` 模型路由，继续尝试插件方法。
    } on BaotaException catch (error) {
      final fallback =
          error.kind == BaotaFailureKind.unsupported ||
          (error.kind == BaotaFailureKind.business &&
              _isRouteMissingMessage(error.rawMessage ?? error.message));
      if (!fallback) rethrow;
    } on ApiBusinessException catch (error) {
      // 只有“方法/路由不存在”才回退；真实的业务错误直接抛出，避免被
      // 旧接口的成功响应掩盖。
      if (!_isRouteMissingMessage(error.message)) rethrow;
    } on ApiFormatException {
      // 部分版本该路由返回 HTML/空内容，回退到插件方法。
    }
    return _map('get_safe_logs_sql', params);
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

  Future<Map<String, dynamic>> _modelMap(
    String route,
    Map<String, Object?> params,
  ) async {
    final data = await _api.postRoute(route, params);
    if (data is Map) {
      return _validated(route, Map<String, dynamic>.from(data));
    }
    throw ApiFormatException('宝塔防火墙接口 $route 返回格式异常');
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

  static bool _isRouteMissingMessage(String message) {
    final text = message.toLowerCase();
    return text.contains('找不到') ||
        text.contains('不存在') ||
        text.contains('不支持') ||
        text.contains('not found') ||
        text.contains('unsupported') ||
        text.contains('no such') ||
        text.contains('404');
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

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

/// 插件未安装或方法不支持的信号，仅用于把 WAF 入口标记为不可用。
class BaotaWafUnavailable implements Exception {
  const BaotaWafUnavailable();
}
