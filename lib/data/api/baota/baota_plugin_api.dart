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
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    final status = map['status'];
    if (status == false || status == 'false' || status == 0) return null;
    final payload = map['msg'] is Map
        ? Map<String, dynamic>.from(map['msg'] as Map)
        : map;
    // 未找到时面板可能返回空对象或 false；没有插件特征字段就当作不存在。
    if (!payload.containsKey('name') &&
        !payload.containsKey('setup') &&
        !payload.containsKey('versions')) {
      return null;
    }
    return BaotaPluginInfo.fromJson(name, payload);
  }

  /// 安装插件。已安装时直接返回，避免重复调用安装脚本。
  Future<void> install(String name) async {
    final info = await find(name);
    if (info == null) {
      throw const BaotaPluginException('插件不存在或当前账号无权限');
    }
    if (info.installed) return;
    if (info.availableVersion.isEmpty) {
      throw const BaotaPluginException('未找到可安装的插件版本');
    }
    await _client.post(pluginPath, {
      'action': 'install_plugin',
      'sName': name,
      'version': info.availableVersion,
      if (info.availableMinVersion.isNotEmpty)
        'min_version': info.availableMinVersion,
    }, true);
  }
}

class BaotaPluginException implements Exception {
  const BaotaPluginException(this.message);

  final String message;

  @override
  String toString() => message;
}
