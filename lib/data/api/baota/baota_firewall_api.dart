import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_security_dtos.dart';

/// 宝塔系统防火墙接口。
///
/// 面板的 `GetList` 在当前版本不返回数据（会 404），因此端口规则改从
/// `/data?action=getData&table=firewall` 读取；增删端口、启停防火墙与
/// SSH 配置仍走 `/firewall` 的 action。
class BaotaFirewallApi {
  BaotaFirewallApi(this._client);

  final BaotaClient _client;

  static const _route = '/firewall';

  Future<BaotaFirewallStatus> getStatus() async {
    final data = await _client.post(_route, {'action': 'GetSshInfo'});
    if (data is! Map) {
      throw const FormatException('防火墙状态返回格式异常');
    }
    return BaotaFirewallStatus.fromJson(Map<String, dynamic>.from(data));
  }

  /// 放行端口列表。宝塔把端口与 IP 规则混在同一张表里。
  Future<List<BaotaFirewallRule>> listRules() async {
    final data = await _client.post('/data', {
      'action': 'getData',
      'table': 'firewall',
      'p': 1,
      'limit': 500,
    });
    if (data is! Map) return const [];
    final rows = data['data'];
    if (rows is! List) return const [];
    return [
      for (final row in rows.whereType<Map>())
        BaotaFirewallRule.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  Future<void> addPort({required String port, String remark = ''}) async {
    await _client.post(_route, {
      'action': 'AddAcceptPort',
      'port': port,
      'ps': remark,
    }, true);
  }

  /// 删除规则需要同时提供数据库行 id 和端口。
  Future<void> deleteRule({required String id, required String port}) async {
    await _client.post(_route, {
      'action': 'DelAcceptPort',
      'id': id,
      'port': port,
    }, true);
  }

  /// 面板接口是「切换」语义：先读当前状态，只在需要时调用。
  Future<void> setFirewallEnabled(bool enabled, {required bool current}) async {
    if (enabled == current) return;
    await _client.post(_route, {'action': 'SetFirewallStatus'}, true);
  }

  /// 面板的 `SetPing` 内部会取反：传入 `1` 表示恢复 ping，传入 `0` 表示禁 ping。
  Future<void> setPingEnabled(bool enabled) async {
    await _client.post(_route, {
      'action': 'SetPing',
      'status': enabled ? '1' : '0',
    }, true);
  }

  /// `SetSshStatus` 的 status=1 表示停止，0 表示启动。
  Future<void> setSshEnabled(bool enabled) async {
    await _client.post(_route, {
      'action': 'SetSshStatus',
      'status': enabled ? '0' : '1',
    }, true);
  }

  Future<void> setSshPort(int port) async {
    await _client.post(_route, {'action': 'SetSshPort', 'port': '$port'}, true);
  }
}
