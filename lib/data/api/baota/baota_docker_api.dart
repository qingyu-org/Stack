import 'dart:convert';

import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔 Docker 容器接口。
///
/// 宝塔把 Docker 拆成独立插件，不同版本的路径不同：
/// - 面板 v11：`GET /btdocker/container/<方法>`；
/// - 部分旧版本：`POST /mod/docker/com/<方法>/stype`。
/// 只有主路径明确 404 时才回退，鉴权/网络错误直接抛出。
class BaotaDockerApi {
  const BaotaDockerApi(this._client);

  final BaotaClient _client;

  static const dockerPath = '/btdocker/container';
  static const legacyDockerPath = '/mod/docker/com';
  static const imagePath = '/btdocker/image';
  static const volumePath = '/btdocker/volume';
  static const networkPath = '/btdocker/network';
  static const projectPath = '/btdocker/project';

  Future<List<BaotaDockerContainer>> listContainers() async {
    try {
      final data = await _client.getSigned('$dockerPath/get_list');
      return BaotaDockerContainer.listFromJson(data);
    } on BaotaException catch (error) {
      if (error.kind != BaotaFailureKind.unsupported) rethrow;
    }
    final data = await _client.postForm('$legacyDockerPath/get_list/stype');
    return BaotaDockerContainer.listFromJson(data);
  }

  Future<void> operate(BaotaDockerContainer container, String operation) async {
    assert(
      const {'start', 'stop', 'restart'}.contains(operation),
      'unsupported docker operation: $operation',
    );
    final identifier = container.id.isNotEmpty ? container.id : container.name;
    try {
      await _client.getSigned(
        '$dockerPath/$operation',
        query: {'id': identifier, 'name': container.name},
      );
      return;
    } on BaotaException catch (error) {
      if (error.kind != BaotaFailureKind.unsupported) rethrow;
    }
    await _client.postForm(
      '$legacyDockerPath/$operation/stype',
      fields: {'id': identifier, 'name': container.name},
    );
  }

  /// 读取容器 inspect，用于“设置容器”表单预填。
  Future<BaotaDockerContainerConfig> getContainerConfig(String id) async {
    final data = await _client.getSigned(
      '$dockerPath/get_container_info',
      query: {'id': id},
    );
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      final msg = map['msg'];
      if (msg is Map) {
        return BaotaDockerContainerConfig.fromInspect(
          Map<String, dynamic>.from(msg),
        );
      }
      return BaotaDockerContainerConfig.fromInspect(map);
    }
    throw const ApiFormatException('宝塔容器详情返回格式异常');
  }

  /// 新建容器。`data` 是面板前端使用的 JSON 字符串。
  Future<void> createContainer(BaotaDockerContainerConfig config) async {
    await _client.post('$dockerPath/run', {
      'data': jsonEncode(config.toCreatePayload()),
    }, true);
  }

  /// 编辑容器。宝塔会先创建同名临时容器验证配置，再替换旧容器。
  Future<void> updateContainer(BaotaDockerContainerConfig config) async {
    if (config.id.isEmpty) {
      throw const ApiFormatException('容器 ID 为空，无法保存设置');
    }
    await _client.post('$dockerPath/upgrade_container', {
      'data': jsonEncode(config.toUpdatePayload()),
    }, true);
  }

  /// 本地镜像列表。
  Future<List<BaotaDockerImage>> listImages() async {
    final data = await _client.getSigned('$imagePath/image_list');
    return BaotaDockerImage.listFromJson(data);
  }

  /// 清理未被容器使用的悬空镜像。
  Future<void> pruneImages() => _action('$imagePath/prune');

  /// 清理已停止的容器。
  Future<void> pruneContainers() => _action('$dockerPath/prune');

  /// 数据卷列表。
  Future<List<BaotaDockerVolume>> listVolumes() async {
    final data = await _client.getSigned('$volumePath/get_volume_list');
    return BaotaDockerVolume.listFromJson(data);
  }

  /// 创建数据卷。
  Future<void> addVolume({required String name, String driver = 'local'}) {
    return _action(
      '$volumePath/add',
      query: {'name': name, 'driver': driver.isEmpty ? 'local' : driver},
    );
  }

  /// 网络列表。
  Future<List<BaotaDockerNetwork>> listNetworks() async {
    final data = await _client.getSigned('$networkPath/get_host_network');
    return BaotaDockerNetwork.listFromJson(data);
  }

  /// 创建自定义网络。
  Future<void> createNetwork({
    required String name,
    String driver = 'bridge',
  }) {
    return _action(
      '$networkPath/create_network',
      query: {'name': name, 'driver': driver.isEmpty ? 'bridge' : driver},
    );
  }

  /// 清理未使用的网络。
  Future<void> pruneNetworks() => _action('$networkPath/prune');

  /// Compose 项目列表。
  Future<List<BaotaDockerProject>> listProjects() async {
    final data = await _client.getSigned('$projectPath/get_project_list');
    return BaotaDockerProject.listFromJson(data);
  }

  /// 应用商店目录（`/mod/docker/com/get_apps/stype`）。
  Future<List<BaotaDockerApp>> listApps() async {
    final data = await _client.post(
      '/mod/docker/com/get_apps/stype',
      const {},
      true,
    );
    return BaotaDockerApp.listFromJson(data);
  }

  /// 从应用商店安装应用。
  Future<void> createApp({
    required String appName,
    required String serviceName,
    required String majorVersion,
    required String minorVersion,
    bool allowAccess = true,
    bool disableDomain = false,
    String cpus = '',
    String memoryLimit = '',
    Map<String, String> params = const {},
  }) async {
    final data = await _client.post('/mod/docker/com/create_app/stype', {
      'app_name': appName,
      'service_name': serviceName,
      'm_version': majorVersion,
      's_version': minorVersion,
      'allow_access': allowAccess ? '1' : '0',
      if (disableDomain) 'disable_domain': '1',
      if (cpus.trim().isNotEmpty) 'cpus': cpus.trim(),
      if (memoryLimit.trim().isNotEmpty) 'memory_limit': memoryLimit.trim(),
      ...params,
    }, true);
    if (data is Map && data['status'] == false) {
      final message = '${data['msg'] ?? data['message'] ?? ''}'.trim();
      throw BaotaException(
        BaotaFailureKind.business,
        message.isEmpty ? '面板未确认安装结果' : message,
      );
    }
  }

  Future<void> _action(String path, {Map<String, dynamic>? query}) async {
    final data = await _client.getSigned(path, query: query);
    if (data is Map && data['status'] == false) {
      final message = '${data['msg'] ?? data['message'] ?? ''}'.trim();
      throw BaotaException(
        BaotaFailureKind.business,
        message.isEmpty ? '面板未确认操作结果' : message,
      );
    }
  }
}
