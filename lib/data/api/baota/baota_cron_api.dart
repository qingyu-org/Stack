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
    String hour = '',
    String minute = '',
    String week = '',
    String target = '',
    String note = '',
    int save = 3,
    String backupTo = 'localhost',
    String dbType = 'mysql',
    String exclusion = '',
  }) async {
    await _client.post(cronPath, {
      'action': 'AddCrontab',
      ..._cronPayload(
        name: name,
        type: type,
        where1: where1,
        hour: hour,
        minute: minute,
        week: week,
        shellType: shellType,
        command: command,
        target: target,
        note: note,
        save: save,
        backupTo: backupTo,
        dbType: dbType,
        exclusion: exclusion,
      ),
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
    String hour = '',
    String minute = '',
    String week = '',
    String target = '',
    String note = '',
    int save = 3,
    String backupTo = 'localhost',
    String dbType = 'mysql',
    String exclusion = '',
  }) async {
    await _client.post(cronPath, {
      'action': 'modify_crond',
      'id': id,
      ..._cronPayload(
        name: name,
        type: type,
        where1: where1,
        hour: hour,
        minute: minute,
        week: week,
        shellType: shellType,
        command: command,
        target: target,
        note: note,
        save: save,
        backupTo: backupTo,
        dbType: dbType,
        exclusion: exclusion,
      ),
    }, true);
  }

  /// 宝塔 AddCrontab / modify_crond 共用的表单字段。
  ///
  /// 面板要求 `hour`、`minute`、`where1`、`week` 等键始终存在（可以为空
  /// 字符串）；备份任务的 `sName` 是目标名称（多个用逗号连接，`ALL` 表示
  /// 全部），`sBody` 是排除规则而不是目标名称；请求 URL 任务地址放在
  /// `urladdress`。
  Map<String, Object?> _cronPayload({
    required String name,
    required String type,
    required String where1,
    required String hour,
    required String minute,
    required String week,
    required String shellType,
    required String command,
    required String target,
    required String note,
    required int save,
    required String backupTo,
    required String dbType,
    required String exclusion,
  }) {
    final normalizedShellType = shellType == 'toBackup' ? 'site' : shellType;
    final isBackup =
        normalizedShellType == 'site' || normalizedShellType == 'database';
    final isUrl = normalizedShellType == 'toUrl';
    final trimmedName = name.trim();
    final trimmedNote = note.trim();
    final trimmedTarget = target.trim();
    return {
      'name': trimmedName,
      'type': type,
      'where1': where1,
      'hour': hour,
      'minute': minute,
      'week': week,
      'sType': normalizedShellType,
      'sBody': isBackup
          ? exclusion.trim()
          : (isUrl ? '' : command.trim()),
      'sName': isBackup
          ? trimmedTarget
          : (trimmedNote.isNotEmpty ? trimmedNote : trimmedName),
      'urladdress': isUrl ? command.trim() : '',
      'rname': trimmedNote,
      'save': save,
      'backupTo': backupTo.trim().isEmpty ? 'localhost' : backupTo.trim(),
      if (normalizedShellType == 'database')
        'db_type': dbType.trim().isEmpty ? 'mysql' : dbType.trim(),
    };
  }

  Future<void> deleteCronJob(String id) async {
    await _client.post(cronPath, {'action': 'DelCrontab', 'id': id}, true);
  }

  /// 立即执行一次计划任务。
  Future<void> runCronJob(String id) async {
    if (id.isEmpty) return;
    await _client.post(cronPath, {'action': 'StartTask', 'id': id}, true);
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
