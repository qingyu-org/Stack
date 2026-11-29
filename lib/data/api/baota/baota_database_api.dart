import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔数据库接口。
class BaotaDatabaseApi {
  const BaotaDatabaseApi(this._client);

  final BaotaClient _client;

  static const databasePath = '/database';

  Future<List<BaotaDatabase>> listDatabases({
    int page = 1,
    int limit = 200,
    String search = '',
  }) async {
    final data = await _client.postForm(
      databasePath,
      query: {'action': 'GetDatabaseList'},
      fields: {'p': page, 'limit': limit, 'search': search},
    );
    return BaotaDatabase.listFromJson(data);
  }
}
