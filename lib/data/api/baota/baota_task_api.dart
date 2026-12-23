import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_extra_dtos.dart';

/// 面板后台任务队列（安装、备份、升级等异步操作）。
class BaotaTaskApi {
  const BaotaTaskApi(this._client);

  final BaotaClient _client;

  static const taskPath = '/task';

  Future<List<BaotaBackgroundTask>> listTasks() async {
    // 任务队列不会用 `status` 承载数据：返回 `status:false` 只可能是鉴权
    // 失败、接口不存在等错误，不能当成空队列，否则安装任务已在面板执行，
    // 这里却显示“任务队列为空”。
    final data = await _client.post(taskPath, {
      'action': 'get_task_lists',
    }, true);
    return BaotaBackgroundTask.listFromJson(data);
  }
}
