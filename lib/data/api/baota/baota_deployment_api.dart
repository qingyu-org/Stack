import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_extra_dtos.dart';

/// 宝塔一键部署（`POST /deployment`）。
class BaotaDeploymentApi {
  const BaotaDeploymentApi(this._client);

  final BaotaClient _client;

  static const deploymentPath = '/deployment';

  Future<List<BaotaDeployPackage>> listPackages() async {
    final data = await _client.post(deploymentPath, {
      'action': 'GetList',
    }, true);
    return BaotaDeployPackage.listFromJson(data);
  }

  /// 将软件包安装到目标站点。`projectType` 为 `php` 或 `java`。
  Future<BaotaDeployResult> setup({
    required String packageName,
    required String siteName,
    String projectType = 'php',
  }) async {
    final data = await _client.post(deploymentPath, {
      'action': 'SetupPackage',
      'dname': packageName,
      'site_name': siteName,
      'project_type': projectType,
    }, true);
    return BaotaDeployResult.fromJson(data);
  }

  Future<void> delete({required String packageName, required String siteName}) {
    return _client.post(deploymentPath, {
      'action': 'DelPackage',
      'dname': packageName,
      'site_name': siteName,
    }, true);
  }

  /// 当前部署任务的进度；没有任务时面板返回 `null`。
  Future<Object?> getSpeed() {
    return _client.post(deploymentPath, {'action': 'GetSpeed'}, false);
  }

  Future<String> getLog() async {
    final data = await _client.post(deploymentPath, {
      'action': 'GetInLog',
    }, false);
    if (data is Map) return '${data['msg'] ?? ''}';
    return '$data';
  }
}
