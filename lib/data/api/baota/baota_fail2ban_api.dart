import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_fail2ban_dtos.dart';
import '../../dto/baota/baota_parsing.dart';
import '../baota_api.dart';
import 'baota_plugin_call.dart';

/// 宝塔 Fail2ban Manager（`fail2ban` 插件）接口。
class BaotaFail2banApi {
  const BaotaFail2banApi(this._api);

  final BaotaApi _api;

  static const pluginName = 'fail2ban';

  BaotaPluginCall get _call => BaotaPluginCall(_api, pluginName);

  Future<bool> isRunning() async {
    final data = await _call.decoded('get_fail2ban_status', const {}, true);
    if (data is Map) return baotaBool(data['status'] ?? data['msg']) ?? false;
    return baotaBool(data) ?? false;
  }

  Future<void> setRunning(bool running) async {
    final current = await isRunning();
    if (current == running) return;
    final data = await _call.map('set_fail2ban_status', {
      'type': running ? 'start' : 'stop',
    });
    _ensureOk(data, 'set_fail2ban_status');
  }

  Future<void> reload() async {
    final data = await _call.map('set_fail2ban_status', {'type': 'reload'});
    _ensureOk(data, 'set_fail2ban_status');
  }

  Future<BaotaFail2banAntiInfo> getAntiInfo() async {
    final data = await _call.map('get_anti_info');
    return BaotaFail2banAntiInfo.fromJson(data);
  }

  Future<BaotaFail2banModeList> getModeList() async {
    try {
      final data = await _call.map('get_mode_list');
      final modes = BaotaFail2banModeList.fromJson(data);
      if (modes.server.isEmpty) return BaotaFail2banModeList.fallback;
      return modes;
    } on BaotaPluginUnavailable {
      return BaotaFail2banModeList.fallback;
    }
  }

  Future<List<String>> getSiteNames() async {
    final data = await _call.decoded('get_all_sitename', const {}, true);
    return _parseSiteNames(data);
  }

  Future<BaotaFail2banRuleStatus> getRuleStatus(String mode) async {
    final data = await _call.map('get_status', {'mode': mode});
    return BaotaFail2banRuleStatus.fromJson(data);
  }

  Future<void> unbanIp(String mode, String ip) async {
    final data = await _call.map('ban_ip_release', {'mode': mode, 'ip': ip});
    _ensureOk(data, 'ban_ip_release');
  }

  Future<void> setRuleEnabled(BaotaFail2banRule rule, bool enabled) async {
    final port = rule.port.trim().isNotEmpty
        ? rule.port
        : BaotaFail2banModeList.defaultPortFor(rule.mode);
    await saveRule(
      mode: rule.mode,
      enabled: enabled,
      port: port,
      maxRetry: rule.maxRetry,
      findTime: rule.findTime,
      banTime: rule.banTime,
      dir: rule.dir,
      zoneId: rule.zoneId,
      cdnProvide: rule.cdnProvide,
    );
  }

  /// 新增或修改一条防护规则（`type=add/edit`）。
  Future<void> saveRule({
    required String mode,
    required bool enabled,
    required String port,
    required int maxRetry,
    required int findTime,
    required int banTime,
    bool isNew = false,
    String dir = '',
    String zoneId = '',
    String cdnProvide = '',
  }) async {
    final params = <String, Object?>{
      'type': isNew ? 'add' : 'edit',
      'mode': mode,
      'act': enabled ? 'true' : 'false',
      'maxretry': maxRetry,
      'findtime': findTime,
      'bantime': banTime,
      'port': port,
      if (dir.isNotEmpty) 'dir': dir,
      if (zoneId.isNotEmpty) 'zone_id': zoneId,
      if (cdnProvide.isNotEmpty) 'cdn_provide': cdnProvide,
    };
    final data = await _call.map('set_anti', params);
    _ensureOk(data, 'set_anti');
  }

  Future<void> addSshdRule({
    String port = '22',
    int maxRetry = 5,
    int findTime = 600,
    int banTime = 3600,
  }) async {
    await saveRule(
      mode: 'sshd',
      enabled: true,
      port: port,
      maxRetry: maxRetry,
      findTime: findTime,
      banTime: banTime,
      isNew: true,
    );
  }

  /// 新增站点防护规则，`mode` 为插件返回的 `site-cc` 或 `site-scan`。
  Future<void> addSiteRule({
    required String site,
    required String mode,
    required bool enabled,
    required String port,
    required int maxRetry,
    required int findTime,
    required int banTime,
    String dir = '',
  }) async {
    final isScan = mode.contains('scan');
    final suffix = isScan ? 'scan' : 'cc';
    await saveRule(
      mode: '$site-$suffix',
      enabled: enabled,
      port: port,
      maxRetry: maxRetry,
      findTime: findTime,
      banTime: banTime,
      isNew: true,
      dir: isScan ? dir.trim() : '',
    );
  }

  Future<void> deleteRule(String mode) async {
    final data = await _call.map('del_anti', {'mode': mode});
    _ensureOk(data, 'del_anti');
  }

  Future<List<String>> getWhiteIps() async {
    return _parseIpList(await _call.decoded('get_white_ip', const {}, true));
  }

  Future<void> setWhiteIps(List<String> ips) async {
    final data = await _call.map('set_white_ip', {
      'white_ip': ips.join('\n'),
    });
    _ensureOk(data, 'set_white_ip');
  }

  Future<List<String>> getBlackIps() async {
    return _parseIpList(
      await _call.decoded('get_black_list', const {}, true),
    );
  }

  Future<void> setBlackIps(List<String> ips) async {
    final data = await _call.map('ban_ip', {'black_ip': ips.join('\n')});
    _ensureOk(data, 'ban_ip');
  }

  static List<String> _parseIpList(Object? data) {
    if (data is List) {
      return [
        for (final item in data)
          if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
      ];
    }
    if (data is String) {
      return data
          .split(RegExp(r'[\n,]'))
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  static List<String> _parseSiteNames(Object? data) {
    Object? raw = data;
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      for (final key in ['data', 'msg']) {
        final value = map[key];
        if (value is Map || value is List) {
          raw = value;
          break;
        }
      }
    }
    final names = <String>[];
    if (raw is Map) {
      for (final key in raw.keys) {
        final name = '$key'.trim();
        if (name.isNotEmpty) names.add(name);
      }
    } else if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final name = baotaFirstString(
            Map<String, dynamic>.from(item),
            ['name', 'site_name', 'site'],
          );
          if (name.isNotEmpty) names.add(name);
        } else if (item != null) {
          final name = '$item'.trim();
          if (name.isNotEmpty) names.add(name);
        }
      }
    }
    return names;
  }

  static void _ensureOk(Map<String, dynamic> data, String method) {
    final status = data['status'];
    final failed = status == false || status == 'false' || status == 0;
    if (!failed) return;
    final message = data['msg']?.toString().trim() ?? '';
    throw ApiBusinessException(
      400,
      message.isEmpty ? 'Fail2ban 接口 $method 调用失败' : message,
    );
  }
}
