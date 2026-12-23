import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_plugin_dto.dart';

/// 宝塔软件商店插件接口。
///
/// 插件是否安装不能只看 `get_index_list`（它只返回首页快捷插件），
/// 这里用 `get_soft_find` 按插件名查询，返回 `setup` 标记真实安装状态。
class BaotaPluginApi {
  const BaotaPluginApi(this._client);

  final BaotaClient _client;

  static const pluginPath = '/plugin';

  Future<BaotaPluginInfo?> find(String name) async {
    final data = await _client.post(pluginPath, {
      'action': 'get_soft_find',
      'sName': name,
    });
    // 未找到插件时面板直接返回 false；部分版本返回空对象。
    if (data == null || data == false) return null;
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    final payload = map['msg'] is Map
        ? Map<String, dynamic>.from(map['msg'] as Map)
        : map;
    final hasPluginFields =
        payload.containsKey('name') ||
        payload.containsKey('setup') ||
        payload.containsKey('versions');
    if (!hasPluginFields) {
      // 这里才是接口层失败：例如面板未绑定账号导致云端插件列表不可用。
      // 注意不能把插件自身的 `status`（运行状态）当成失败——未安装的插件
      // 也会带 `status: false` 和完整的 `name/setup/versions` 字段。
      final status = map['status'];
      final failed = status == false || status == 'false' || status == 0;
      if (!failed) return null;
      final message = map['msg']?.toString().trim() ?? '';
      if (message.isEmpty || _isMissingMessage(message)) return null;
      throw BaotaPluginException(message);
    }
    return BaotaPluginInfo.fromJson(name, payload);
  }

  /// 卸载插件。面板会执行插件的卸载脚本并删除插件目录。
  Future<void> uninstall(String name) async {
    await _client.post(pluginPath, {
      'action': 'uninstall_plugin',
      'sName': name,
    }, true);
  }

  static bool _isMissingMessage(String message) {
    final text = message.toLowerCase();
    return text.contains('不存在') ||
        text.contains('找不到') ||
        text.contains('未安装') ||
        text.contains('not found') ||
        text.contains('no such') ||
        text.contains('not exist');
  }

}

class BaotaPluginException implements Exception {
  const BaotaPluginException(this.message);

  final String message;

  @override
  String toString() => message;
}
