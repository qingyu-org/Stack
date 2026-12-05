import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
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
    if (job.id.isEmpty) return;
    try {
      // 当前面板文档使用 set_cron_status；旧版 StartCron/StopCron 在部分
      // 版本会返回“指定参数无效”，因此只在明确不支持时回退。
      await _client.post(cronPath, {
        'action': 'set_cron_status',
        'id': job.id,
        'status': enabled ? '1' : '0',
      }, true);
    } on ApiBusinessException catch (error) {
      if (!_isInvalidParams(error.message)) rethrow;
      await _client.post(cronPath, {
        'action': enabled ? 'StartCron' : 'StopCron',
        'id': job.id,
        'name': job.name,
      }, true);
    }
  }

  static bool _isInvalidParams(String message) {
    final text = message.toLowerCase();
    return text.contains('指定参数无效') ||
        text.contains('参数无效') ||
        text.contains('invalid param') ||
        text.contains('not found');
  }

  /// 新增计划任务。
  Future<void> createCronJob({
    required String name,
    required String type,
    required String where1,
    required String shellType,
    required String command,
    String target = '',
    String note = '',
    int save = 3,
    String backupTo = 'localhost',
  }) async {
    final isBackup = shellType == 'site' || shellType == 'database';
    await _client.post(cronPath, {
      'action': 'AddCrontab',
      'name': name,
      'type': type,
      'where1': where1,
      'sType': shellType,
      'sBody': isBackup ? target.trim() : command,
      'sName': isBackup
          ? target.trim()
          : (note.trim().isNotEmpty ? note.trim() : name),
      if (note.trim().isNotEmpty) 'rname': note.trim(),
      'save': isBackup ? save : 0,
      'backupTo': backupTo,
      if (shellType == 'database') 'db_type': 'mysql',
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
    String target = '',
    String note = '',
    int save = 3,
    String backupTo = 'localhost',
  }) async {
    final isBackup = shellType == 'site' || shellType == 'database';
    await _client.post(cronPath, {
      'action': 'modify_crond',
      'id': id,
      'name': name,
      'type': type,
      'where1': where1,
      'sType': shellType,
      'sBody': isBackup ? target.trim() : command,
      'sName': isBackup
          ? target.trim()
          : (note.trim().isNotEmpty ? note.trim() : name),
      if (note.trim().isNotEmpty) 'rname': note.trim(),
      'save': isBackup ? save : 0,
      'backupTo': backupTo,
      if (shellType == 'database') 'db_type': 'mysql',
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
