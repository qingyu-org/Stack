import '../../../core/network/baota_client.dart';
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
}
