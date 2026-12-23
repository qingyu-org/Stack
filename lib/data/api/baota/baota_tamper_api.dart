import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_tamper_dtos.dart';
import '../baota_api.dart';
import 'baota_plugin_call.dart';

/// 宝塔网站防篡改（`tamper_proof` 插件）接口。
///
/// 站点开关 `set_site_status` 是切换语义，调用前先读取当前状态；服务启停
/// `service_admin` 是显式 start/stop。
class BaotaTamperApi {
  const BaotaTamperApi(this._api);

  final BaotaApi _api;

  static const pluginName = 'tamper_proof';

  BaotaPluginCall get _call => BaotaPluginCall(_api, pluginName);

  Future<BaotaTamperOverview> getOverview({String? day}) async {
    final data = await _call.map(
      'get_index',
      {if (day != null && day.isNotEmpty) 'day': day},
    );
    _ensureOk(data, 'get_index');
    return BaotaTamperOverview.fromJson(data);
  }

  Future<void> setServiceRunning(bool running) async {
    final data = await _call.map('service_admin', {
      'serviceStatus': running ? 'start' : 'stop',
    });
    _ensureOk(data, 'service_admin');
  }

  Future<BaotaTamperSite?> findSite(String siteName) async {
    Object? raw;
    try {
      raw = await _call.decoded('get_site_find', {'siteName': siteName});
    } on BaotaPluginUnavailable {
      return null;
    }
    if (raw == null || raw == false) return null;
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      if (map['status'] == false) {
        final msg = map['msg']?.toString().trim() ?? '';
        if (msg.contains('不存在') || msg.toLowerCase().contains('not found')) {
          return null;
        }
        _ensureOk(map, 'get_site_find');
      }
      final site = BaotaTamperSite.fromJson(map);
      if (site.siteName.isEmpty && site.path.isEmpty) return null;
      return site;
    }
    return null;
  }

  Future<void> setSiteEnabled(String siteName, bool enabled) async {
    final current = await findSite(siteName);
    if (current == null) {
      throw const ApiBusinessException(404, '指定站点不存在');
    }
    if (current.enabled == enabled) return;
    final data = await _call.map('set_site_status', {'siteName': siteName});
    _ensureOk(data, 'set_site_status');
  }

  Future<void> addExcludePath(String siteName, String path) async {
    final data = await _call.map('add_excloud', {
      'siteName': siteName,
      'excludePath': path,
    });
    _ensureOk(data, 'add_excloud');
  }

  Future<void> removeExcludePath(String siteName, String path) async {
    final data = await _call.map('remove_excloud', {
      'siteName': siteName,
      'excludePath': path,
    });
    _ensureOk(data, 'remove_excloud');
  }

  Future<void> addProtectExt(String siteName, String ext) async {
    final data = await _call.map('add_protect_ext', {
      'siteName': siteName,
      'protectExt': ext,
    });
    _ensureOk(data, 'add_protect_ext');
  }

  Future<void> removeProtectExt(String siteName, String ext) async {
    final data = await _call.map('remove_protect_ext', {
      'siteName': siteName,
      'protectExt': ext,
    });
    _ensureOk(data, 'remove_protect_ext');
  }

  Future<BaotaTamperSiteLogs> getSiteLogs(
    String siteName, {
    String? day,
  }) async {
    final data = await _call.map('get_safe_logs', {
      'siteName': siteName,
      if (day != null && day.isNotEmpty) 'day': day,
    });
    return BaotaTamperSiteLogs.fromJson(data);
  }

  Future<List<BaotaTamperOperationLog>> getOperationLogs({int page = 1}) async {
    final data = await _call.map('get_logs', {'p': page});
    final payload = data['msg'] is Map
        ? Map<String, dynamic>.from(data['msg'] as Map)
        : data;
    final rows = payload['data'];
    final list = rows is List ? rows : const [];
    return [
      for (final item in list)
        if (item is Map)
          BaotaTamperOperationLog.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  static void _ensureOk(Map<String, dynamic> data, String method) {
    final status = data['status'];
    final failed = status == false || status == 'false' || status == 0;
    if (!failed) return;
    final message = data['msg']?.toString().trim() ?? '';
    throw ApiBusinessException(
      400,
      message.isEmpty ? '网站防篡改接口 $method 调用失败' : message,
    );
  }
}
