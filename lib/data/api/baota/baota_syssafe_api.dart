import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_syssafe_dtos.dart';
import '../baota_api.dart';
import 'baota_plugin_call.dart';

/// 宝塔系统加固（`syssafe` 插件）接口。
///
/// 总开关 `set_open` 和单项开关 `set_safe_status` 都是切换语义；这里先读取
/// 当前状态，只有目标状态不同才调用。
class BaotaSysSafeApi {
  const BaotaSysSafeApi(this._api);

  final BaotaApi _api;

  static const pluginName = 'syssafe';

  BaotaPluginCall get _call => BaotaPluginCall(_api, pluginName);

  Future<BaotaSysSafeStatus> getStatus() async {
    final data = await _call.map('get_safe_status');
    return BaotaSysSafeStatus.fromJson(data);
  }

  Future<void> setEnabled(bool enabled) async {
    final status = await getStatus();
    if (status.enabled == enabled) return;
    final data = await _call.map('set_open');
    _ensureOk(data, 'set_open');
  }

  Future<void> setItemEnabled(String key, bool enabled) async {
    final status = await getStatus();
    final current = status.items
        .where((item) => item.key == key)
        .map((item) => item.enabled)
        .firstOrNull;
    if (current == null) {
      throw ApiBusinessException(404, '未找到系统加固项: $key');
    }
    if (current == enabled) return;
    final data = await _call.map('set_safe_status', {'s_key': key});
    _ensureOk(data, 'set_safe_status');
  }

  Future<BaotaSysSafeConfig> getSafeConfig(String key) async {
    final data = await _call.map('get_safe_config', {'s_key': key});
    return BaotaSysSafeConfig.fromJson(data);
  }

  Future<void> addSafePath({
    required String key,
    required String path,
    required String chattr,
    required String dMode,
  }) async {
    final data = await _call.map('add_safe_path', {
      's_key': key,
      'path': path,
      'chattr': chattr,
      'd_mode': dMode,
    });
    _ensureOk(data, 'add_safe_path');
  }

  Future<void> removeSafePath({
    required String key,
    required String path,
  }) async {
    final data = await _call.map('remove_safe_path', {
      's_key': key,
      'path': path,
    });
    _ensureOk(data, 'remove_safe_path');
  }

  Future<BaotaSysSshConfig> getSshConfig() async {
    final data = await _call.map('get_ssh_config');
    return BaotaSysSshConfig.fromJson(data);
  }

  Future<void> saveSshConfig({
    required int cycle,
    required int limit,
    required int limitCount,
  }) async {
    final data = await _call.map('save_ssh_config', {
      'cycle': cycle,
      'limit': limit,
      'limit_count': limitCount,
    });
    _ensureOk(data, 'save_ssh_config');
  }

  Future<List<String>> getProcessWhitelist() async {
    final data = await _call.decoded('get_process_white');
    return _stringList(data);
  }

  Future<void> addProcessWhite(String name) async {
    final data = await _call.map('add_process_white', {
      'process_name': name,
    });
    _ensureOk(data, 'add_process_white');
  }

  Future<void> removeProcessWhite(String name) async {
    final data = await _call.map('remove_process_white', {
      'process_name': name,
    });
    _ensureOk(data, 'remove_process_white');
  }

  Future<List<BaotaSysSshLimit>> getBlockedIps() async {
    final data = await _call.decoded('get_ssh_limit_info');
    final rawList = data is List
        ? data
        : data is Map && data['data'] is List
        ? data['data'] as List
        : const [];
    return [
      for (final item in rawList)
        if (item is Map)
          BaotaSysSshLimit.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<void> addBlockedIp(String ip) async {
    final data = await _call.map('add_ssh_limit', {'ip': ip});
    _ensureOk(data, 'add_ssh_limit');
  }

  Future<void> removeBlockedIp(String ip) async {
    final data = await _call.map('remove_ssh_limit', {'ip': ip});
    _ensureOk(data, 'remove_ssh_limit');
  }

  static List<String> _stringList(Object? data) {
    final rawList = data is List
        ? data
        : data is Map && data['data'] is List
        ? data['data'] as List
        : data is Map && data['msg'] is List
        ? data['msg'] as List
        : data is String && data.trim().isNotEmpty
        ? data.split('\n')
        : const [];
    return [
      for (final item in rawList)
        if (item is Map && item['name'] != null)
          '${item['name']}'.trim()
        else if (item != null && '$item'.trim().isNotEmpty)
          '$item'.trim(),
    ];
  }

  static void _ensureOk(Map<String, dynamic> data, String method) {
    final status = data['status'];
    final failed = status == false || status == 'false' || status == 0;
    if (!failed) return;
    final message = data['msg']?.toString().trim() ?? '';
    throw ApiBusinessException(
      400,
      message.isEmpty ? '系统加固接口 $method 调用失败' : message,
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
