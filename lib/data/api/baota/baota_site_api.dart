import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔站点接口。
class BaotaSiteApi {
  const BaotaSiteApi(this._client);

  final BaotaClient _client;

  static const sitePath = '/site';

  Future<List<BaotaSite>> listSites({
    int page = 1,
    int limit = 200,
    String search = '',
  }) async {
    final data = await _client.postForm(
      sitePath,
      query: {'action': 'GetSiteList'},
      fields: {
        'p': page,
        'limit': limit,
        'type': -1,
        'order': 'id desc',
        'tojs': 'site',
        'search': search,
      },
    );
    return BaotaSite.listFromJson(data);
  }

  Future<void> setRunning(BaotaSite site, bool running) async {
    await _client.postForm(
      sitePath,
      query: {'action': running ? 'SiteStart' : 'SiteStop'},
      fields: {if (site.id.isNotEmpty) 'id': site.id, 'name': site.name},
    );
  }
}
