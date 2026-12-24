import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_extra_dtos.dart';
import 'baota_file_api.dart';

/// 宝塔备份列表与恢复。
///
/// 备份记录统一从面板 SQLite 的 `backup` 表读取；恢复时站点备份解压回
/// 站点目录，数据库备份走面板的 SQL 导入动作。不同版本的导入 action 名
/// 不一致，按 `InputSql` → `ImportDatabase` → `ImportSql` 依次尝试。
class BaotaBackupApi {
  const BaotaBackupApi(this._client);

  final BaotaClient _client;

  Future<List<BaotaBackup>> listBackups({int page = 1, int limit = 200}) async {
    final data = await _client.post('/data', {
      'action': 'getData',
      'table': 'backup',
      'p': page,
      'limit': limit,
      'type': -1,
    });
    final rows = data is Map ? data['data'] : data;
    if (rows is! List) return const [];
    return [
      for (final row in rows.whereType<Map>())
        BaotaBackup.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  /// 下载备份文件到本地路径。
  Future<void> downloadBackup(
    BaotaBackup backup,
    String savePath, {
    void Function(int received, int total)? onReceiveProgress,
  }) {
    if (backup.path.trim().isEmpty) {
      throw const ApiFormatException('备份文件路径为空，无法下载');
    }
    return BaotaFileApi(
      _client,
    ).download(backup.path, savePath, onReceiveProgress: onReceiveProgress);
  }

  /// 恢复数据库备份。
  Future<void> restoreDatabase({
    required String filePath,
    required String databaseName,
  }) async {
    final actions = ['InputSql', 'ImportDatabase', 'ImportSql'];
    Object? lastError;
    for (final action in actions) {
      try {
        await _client.post('/database', {
          'action': action,
          'file': filePath,
          'name': databaseName,
          'db_name': databaseName,
          'sid': 0,
        }, true);
        return;
      } catch (error) {
        lastError = error;
      }
    }
    if (lastError != null) throw lastError;
  }

  /// 恢复站点备份：把备份压缩包解压回站点根目录。
  Future<void> restoreSite({
    required String archivePath,
    required String sitePath,
  }) {
    return BaotaFileApi(
      _client,
    ).extract(archivePath: archivePath, targetDir: sitePath);
  }
}
