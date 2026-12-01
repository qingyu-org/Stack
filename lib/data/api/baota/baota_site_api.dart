import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔站点接口。
///
/// 站点列表使用面板自己的表格接口 `/data?action=getData&table=sites`；
/// `/site?action=GetSiteList` 在面板 v11 中并不存在，调用会返回
/// 「指定参数无效」。action 必须放在 query，而不是表单体。
class BaotaSiteApi {
  const BaotaSiteApi(this._client);

  final BaotaClient _client;

  static const sitePath = '/site';
  static const dataPath = '/data';

  Future<List<BaotaSite>> listSites({
    int page = 1,
    int limit = 200,
    String search = '',
  }) async {
    final data = await _client.postForm(
      dataPath,
      query: {'action': 'getData'},
      fields: {
        'table': 'sites',
        'p': page,
        'limit': limit,
        'type': -1,
        'order': 'id desc',
        if (search.trim().isNotEmpty) 'search': search.trim(),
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

  Future<void> deleteSite(BaotaSite site) async {
    await _client.postForm(
      sitePath,
      query: {'action': 'DeleteSite'},
      fields: {'id': site.id, 'webname': site.name},
    );
  }
}
