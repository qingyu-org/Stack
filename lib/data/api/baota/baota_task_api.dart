import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_extra_dtos.dart';

/// 面板后台任务队列（安装、备份、升级等异步操作）。
class BaotaTaskApi {
  const BaotaTaskApi(this._client);

  final BaotaClient _client;

  static const taskPath = '/task';

  Future<List<BaotaBackgroundTask>> listTasks() async {
    final data = await _client.post(taskPath, {
      'action': 'get_task_lists',
    }, false);
    return BaotaBackgroundTask.listFromJson(data);
  }
}
