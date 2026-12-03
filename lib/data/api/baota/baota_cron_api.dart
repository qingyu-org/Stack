import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔计划任务接口。
class BaotaCronApi {
  const BaotaCronApi(this._client);

  final BaotaClient _client;

  static const cronPath = '/crontab';

  Future<List<BaotaCronJob>> listCronJobs({int page = 1}) async {
    final data = await _client.postForm(
      cronPath,
      query: {'action': 'GetCrontab'},
      fields: {'p': page},
    );
    return BaotaCronJob.listFromJson(data);
  }

  Future<void> setEnabled(BaotaCronJob job, bool enabled) async {
    await _client.postForm(
      cronPath,
      query: {'action': enabled ? 'StartCron' : 'StopCron'},
      fields: {if (job.id.isNotEmpty) 'id': job.id, 'name': job.name},
    );
  }

  /// 新增计划任务。
  Future<void> createCronJob({
    required String name,
    required String type,
    required String where1,
    required String shellType,
    required String command,
    String note = '',
  }) async {
    await _client.post(cronPath, {
      'action': 'AddCrontab',
      'name': name,
      'type': type,
      'where1': where1,
      'sType': shellType,
      'sBody': command,
      if (note.trim().isNotEmpty) 'sName': note.trim(),
      'save': 0,
      'backupTo': 'localhost',
    }, true);
  }

  /// 修改计划任务。
  Future<void> updateCronJob({
    required String id,
    required String name,
    required String type,
    required String where1,
    required String shellType,
    required String command,
    String note = '',
  }) async {
    await _client.post(cronPath, {
      'action': 'modify_crond',
      'id': id,
      'name': name,
      'type': type,
      'where1': where1,
      'sType': shellType,
      'sBody': command,
      if (note.trim().isNotEmpty) 'sName': note.trim(),
    }, true);
  }

  Future<void> deleteCronJob(String id) async {
    await _client.post(cronPath, {'action': 'DelCrontab', 'id': id}, true);
  }

  /// 清除任务日志。
  Future<void> clearCronLogs(String id) async {
    await _client.post(cronPath, {'action': 'DelLogs', 'id': id}, true);
  }

  /// 读取任务日志；面板以 `msg` 返回文本。
  Future<String> getCronLogs(String id) async {
    final data = await _client.post(cronPath, {'action': 'GetLogs', 'id': id});
    if (data is Map) {
      return '${data['msg'] ?? ''}'.trim();
    }
    return '${data ?? ''}'.trim();
  }
}
