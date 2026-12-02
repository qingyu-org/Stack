import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_security_dtos.dart';

/// 宝塔 SSH 安全管理接口（`/ssh_security`）。
class BaotaSshSecurityApi {
  BaotaSshSecurityApi(this._client);

  final BaotaClient _client;

  static const _route = '/ssh_security';

  Future<BaotaSshConfig> getConfig() async {
    final data = await _client.post(_route, {'action': 'get_config'});
    if (data is! Map) {
      throw const FormatException('SSH 配置返回格式异常');
    }
    return BaotaSshConfig.fromJson(Map<String, dynamic>.from(data));
  }

  Future<void> setPasswordLogin(bool enabled) async {
    await _client.post(_route, {
      'action': enabled ? 'set_password' : 'stop_password',
    }, true);
  }

  /// [type] 取值见 [BaotaSshConfig.rootLoginTypes]。
  Future<void> setRootLogin(String type) async {
    await _client.post(_route, {'action': 'set_root', 'p_type': type}, true);
  }

  /// 读取当前公钥（不存在时返回空字符串）。
  Future<String> getPublicKey() async {
    final data = await _client.post(_route, {'action': 'get_key'});
    if (data is Map) {
      final message = data['msg'];
      return message is String ? message : '';
    }
    return data is String ? data : '';
  }

  /// SSH 安全基线检测。
  Future<List<BaotaSshScanItem>> scan() async {
    final data = await _client.post(_route, {'action': 'san_ssh_security'});
    if (data is! Map) return const [];
    final result = data['result'];
    if (result is! List) return const [];
    return [
      for (final item in result.whereType<Map>())
        BaotaSshScanItem.fromJson(Map<String, dynamic>.from(item)),
    ];
  }
}
