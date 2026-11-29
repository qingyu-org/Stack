import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔 Docker 容器接口。
///
/// 宝塔把 Docker 拆成独立插件，不同版本的路径不同。这里优先使用文档中的
/// `/btdocker/container/*`，仅当面板明确返回 404/不支持时才回退到
/// `/mod/docker/container/*`；其它错误直接抛出，避免掩盖鉴权问题。
class BaotaDockerApi {
  const BaotaDockerApi(this._client);

  final BaotaClient _client;

  static const dockerPath = '/btdocker/container';
  static const legacyDockerPath = '/mod/docker/container';

  Future<List<BaotaDockerContainer>> listContainers() async {
    final data = await _withFallback(
      (path) => _client.getSigned('$path/get_list'),
    );
    return BaotaDockerContainer.listFromJson(data);
  }

  Future<void> operate(BaotaDockerContainer container, String operation) async {
    assert(
      const {'start', 'stop', 'restart'}.contains(operation),
      'unsupported docker operation: $operation',
    );
    final identifier = container.id.isNotEmpty ? container.id : container.name;
    await _withFallback(
      (path) => _client.getSigned(
        '$path/$operation',
        query: {'id': identifier, 'name': container.name},
      ),
    );
  }

  Future<Object?> _withFallback(
    Future<Object?> Function(String path) request,
  ) async {
    try {
      return await request(dockerPath);
    } on BaotaException catch (error) {
      if (error.kind != BaotaFailureKind.unsupported) rethrow;
      return request(legacyDockerPath);
    }
  }
}
