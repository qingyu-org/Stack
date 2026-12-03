import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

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
}
