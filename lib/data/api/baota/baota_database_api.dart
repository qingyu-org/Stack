import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';
import 'baota_plugin_api.dart';

/// 宝塔数据库接口。
///
/// 优先使用表格接口 `/data?action=getData&table=databases`，它能返回
/// 数据库名、用户名、类型和备注。部分精简面板不开放 `/data` 时，退回
/// `/database?action=GetDatabaseList`（返回二维数组，只有库名）。
class BaotaDatabaseApi {
  const BaotaDatabaseApi(this._client);

  final BaotaClient _client;

  static const databasePath = '/database';
  static const dataPath = '/data';
  static const systemPath = '/system';

  Future<List<BaotaDatabase>> listDatabases({
    int page = 1,
    int limit = 200,
    String search = '',
  }) async {
    try {
      final data = await _client.postForm(
        dataPath,
        query: {'action': 'getData'},
        fields: {
          'table': 'databases',
          'p': page,
          'limit': limit,
          'type': -1,
          'order': 'id desc',
          if (search.trim().isNotEmpty) 'search': search.trim(),
        },
      );
      // 空列表是有效结果（面板尚未创建数据库，或 MySQL 未运行时面板也
      // 返回空表）。只有请求本身失败时才回退旧接口。
      return BaotaDatabase.listFromJson(data);
    } on BaotaException {
      // 继续尝试旧版接口。
    }

    final data = await _client.postForm(
      databasePath,
      query: {'action': 'GetDatabaseList'},
      // 文档要求传 id：0 表示本地 MySQL。
      fields: {'id': 0},
    );
    return BaotaDatabase.listFromJson(data);
  }

  /// 新建数据库。`sid=0` 表示本地 MySQL；用户名为空时与库名一致。
  Future<void> createDatabase({
    required String name,
    required String username,
    required String password,
    String access = '%',
    String charset = 'utf8mb4',
    String remark = '',
  }) async {
    await _client.post(databasePath, {
      'action': 'AddDatabase',
      'sid': 0,
      'name': name,
      'db_user': username,
      'password': password,
      'address': access,
      'codeing': charset,
      if (remark.trim().isNotEmpty) 'ps': remark.trim(),
    }, true);
  }

  /// 删除数据库；[id] 是面板 `databases` 表中的行 ID。
  Future<void> deleteDatabase({
    required String id,
    required String name,
    required String username,
  }) async {
    await _client.post(databasePath, {
      'action': 'DeleteDatabase',
      'id': id,
      'sid': 0,
      'name': name,
      'db_user': username,
    }, true);
  }

  /// 立即备份数据库。
  Future<void> backupDatabase(String id) async {
    await _client.post(databasePath, {
      'action': 'ToBackup',
      'id': id,
      'sid': 0,
    }, true);
  }

  /// 从软件商店安装 MySQL。
  ///
  /// 面板会创建后台安装任务，接口返回后安装仍在进行，调用方应刷新后台
  /// 任务队列查看进度。
  ///
  /// [version] / [minVersion] 来自 `get_soft_find` 的 `versions` 列表，
  /// MySQL 依赖它们选择 5.5 / 5.7 / 8.0 等安装脚本；不传则安装面板默认版本。
  Future<BaotaPluginInstallResult> installMysql({
    String version = '',
    String minVersion = '',
  }) => BaotaPluginApi(
    _client,
  ).install('mysql', version: version, minVersion: minVersion);

  /// 启动/停止/重启本地 MySQL 服务（`ServiceAdmin`，服务名 `mysqld`）。
  Future<void> operateMysql(String type) async {
    if (type != 'start' && type != 'stop' && type != 'restart') {
      throw ArgumentError.value(type, 'type', 'unsupported MySQL operation');
    }
    await _client.post(systemPath, {
      'action': 'ServiceAdmin',
      'name': 'mysqld',
      'type': type,
    }, true);
  }

  /// 读取 MySQL 用户及授权主机。
  Future<List<BaotaMysqlUser>> listMysqlUsers() async {
    final data = await _client.post(databasePath, {
      'action': 'GetMysqlUser',
      'sid': 0,
    }, true);
    return BaotaMysqlUser.listFromJson(data);
  }

  /// 新增 MySQL 用户；[host] 通常为 `%` 或 `localhost`。
  Future<void> addMysqlUser({
    required String username,
    required String password,
    String host = '%',
  }) async {
    await _client.post(databasePath, {
      'action': 'AddMysqlUser',
      'sid': 0,
      'username': username,
      'password': password,
      'address': host,
      'db_user': username,
      'host': host,
    }, true);
  }

  /// 删除某个主机上的 MySQL 用户。
  Future<void> deleteMysqlUser({
    required String username,
    required String host,
  }) async {
    await _client.post(databasePath, {
      'action': 'DelMysqlUser',
      'sid': 0,
      'username': username,
      'host': host,
    }, true);
  }

  /// 面板管理的数据库详情：数据大小与表列表。
  Future<BaotaDatabaseInfo> getDatabaseInfo(String name) async {
    final data = await _client.post(databasePath, {
      'action': 'GetInfo',
      'db_name': name,
    }, true);
    final map = _messageMap(data) ?? const <String, dynamic>{};
    return BaotaDatabaseInfo.fromJson(map);
  }

  /// 数据库中的表名列表（`SHOW TABLES`）。
  Future<List<String>> getDatabaseTables(String name) async {
    final data = await _client.post(databasePath, {
      'action': 'get_database_table',
      'sid': 0,
      'name': name,
    }, true);
    final raw = _messageValue(data) ?? data;
    final tables = <String>[];
    if (raw is List) {
      for (final item in raw) {
        final value = item is List && item.isNotEmpty
            ? '${item.first}'
            : '$item';
        if (value.trim().isNotEmpty) tables.add(value.trim());
      }
    }
    return tables;
  }

  /// MySQL 运行状态（`SHOW GLOBAL STATUS`）。
  Future<Map<String, String>> getRunStatus() async {
    final data = await _client.post(databasePath, {
      'action': 'GetRunStatus',
    }, false);
    return _stringMap(_messageMap(data) ?? data);
  }

  /// MySQL 内存相关配置（`GetDbStatus` 的 `mem` 对象）。
  Future<Map<String, String>> getConfigStatus() async {
    final data = await _client.post(databasePath, {
      'action': 'GetDbStatus',
    }, false);
    final map = _messageMap(data) ?? (data is Map ? data : null);
    final mem = map?['mem'];
    if (mem is Map) return _stringMap(mem);
    return _stringMap(map ?? const {});
  }

  /// MySQL 错误日志路径。
  Future<String> getErrorLogPath() async {
    final data = await _client.post(databasePath, {
      'action': 'GetErrorLog',
    }, false);
    return _messageValue(data)?.toString().trim() ?? '';
  }

  /// 慢查询日志全文。
  Future<String> getSlowLogs() async {
    final data = await _client.post(databasePath, {
      'action': 'GetSlowLogs',
    }, false);
    return _messageValue(data)?.toString() ?? '';
  }

  /// MySQL 数据目录与端口。
  Future<Map<String, String>> getMysqlInfo() async {
    final data = await _client.post(databasePath, {
      'action': 'GetMySQLInfo',
    }, false);
    return _stringMap(_messageMap(data) ?? data);
  }

  /// 二进制日志开关与总大小。
  Future<BaotaBinlogStatus> getBinlogStatus() async {
    final data = await _client.post(databasePath, {
      'action': 'BinLog',
      'status': 1,
    }, false);
    return BaotaBinlogStatus.fromJson(_messageMap(data) ?? data);
  }

  /// 二进制日志文件列表。
  Future<List<BaotaBinlogFile>> getBinlogFiles() async {
    final data = await _client.post(databasePath, {
      'action': 'GetMySQLBinlogs',
    }, false);
    final raw = _messageValue(data) ?? data;
    return BaotaBinlogFile.listFromJson(raw);
  }

  /// 清理 [days] 天之前的二进制日志。
  Future<void> clearBinlog(int days) async {
    await _client.post(databasePath, {
      'action': 'ClearMySQLBinlog',
      'days': days,
    }, true);
  }

  static Object? _messageValue(Object? data) {
    if (data is Map) return data['msg'] ?? data;
    return data;
  }

  static Map<String, dynamic>? _messageMap(Object? data) {
    if (data is! Map) return null;
    final msg = data['msg'];
    if (msg is Map) return Map<String, dynamic>.from(msg);
    return Map<String, dynamic>.from(data);
  }

  static Map<String, String> _stringMap(Object? data) {
    if (data is! Map) return const {};
    return {
      for (final entry in data.entries)
        '${entry.key}': entry.value is Map || entry.value is List
            ? ''
            : '${entry.value}',
    }..removeWhere((key, value) => value.isEmpty);
  }
}
