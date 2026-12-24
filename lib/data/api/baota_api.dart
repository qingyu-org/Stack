import 'dart:convert';

import '../../core/network/baota_client.dart';
import '../../core/network/network_exceptions.dart';
import '../dto/baota/baota_site_advanced_dtos.dart';

/// 宝塔面板接口封装。
///
/// 只集中维护路由/action/参数名，业务层不直接拼 URL。接口随面板版本
/// 可能漂移，解析保持宽容：未知字段忽略，缺失字段按空值处理。
class BaotaApi {
  BaotaApi(this._client);

  final BaotaClient _client;

  BaotaClient get client => _client;

  static const systemRoute = '/system';
  static const siteRoute = '/site';
  static const dataRoute = '/data';
  static const filesRoute = '/files';
  static const crontabRoute = '/crontab';
  static const pluginRoute = '/plugin';
  static const warningRoute = '/warning';

  Future<Map<String, dynamic>> _map(
    String route,
    Map<String, Object?> params,
  ) async {
    final data = await _client.post(route, params);
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) return {'data': data};
    throw ApiFormatException('宝塔接口 $route 返回格式不是对象');
  }

  Future<List<dynamic>> _list(String route, Map<String, Object?> params) async {
    final data = await _client.post(route, params);
    if (data is List) return data;
    if (data is Map && data['data'] is List) {
      return data['data'] as List;
    }
    return const [];
  }

  Future<Map<String, dynamic>> getSystemTotal() =>
      _map(systemRoute, {'action': 'GetSystemTotal'});

  Future<Map<String, dynamic>> getAllInfo() =>
      _map(systemRoute, {'action': 'GetAllInfo'});

  /// 实时系统数据。比 `GetAllInfo` 更完整（含磁盘、IO、站点/数据库计数），
  /// 宝塔部分版本会裁剪 `GetAllInfo` 的返回字段。
  Future<Map<String, dynamic>> getNetWork() =>
      _map(systemRoute, {'action': 'GetNetWork'});

  Future<Map<String, dynamic>> getConfig() =>
      _map('/config', {'action': 'get_config'});

  /// MySQL 错误日志路径（`/database?action=GetErrorLog`）。
  ///
  /// 不同版本可能把路径放在 `path`、`msg` 或 `log_file`，这里只做宽容提取；
  /// 找不到时返回空字符串，由调用方显示“面板未返回日志路径”。
  Future<String> getMysqlErrorLogPath() async {
    final data = await _client.post('/database', {'action': 'GetErrorLog'});
    String pick(Object? value) {
      if (value is String) {
        final text = value.trim();
        return text.contains('/') && !text.contains('\n') ? text : '';
      }
      if (value is Map) {
        for (final key in ['path', 'log_file', 'file', 'error_log']) {
          final found = pick(value[key]);
          if (found.isNotEmpty) return found;
        }
        return pick(value['msg']);
      }
      return '';
    }

    return pick(data);
  }

  /// 直接调用面板的 `.json` 模型路由（例如 WAF 的
  /// `/btwaf/attack_report_log.json`）。这类路由不走 `/plugin` 分发。
  Future<dynamic> postRoute(
    String route, [
    Map<String, Object?> params = const {},
  ]) {
    return _client.post(route, params);
  }

  Future<Map<String, dynamic>> getConcifInfo() =>
      _map(systemRoute, {'action': 'GetConcifInfo'});

  Future<List<dynamic>> getCrontab() =>
      _list(crontabRoute, {'action': 'GetCrontab'});

  Future<List<dynamic>> getPlugins() =>
      _list(pluginRoute, {'action': 'get_index_list'});

  /// 插件方法分发：`/plugin?action=a&name=<plugin>&s=<method>`。
  ///
  /// 宝塔的插件（如 Nginx 防火墙 `btwaf`）不走独立路由，全部通过这个
  /// 入口调用；不同面板版本的方法名可能不同，调用方需要容忍失败。
  Future<dynamic> pluginAction(
    String plugin,
    String method, [
    Map<String, Object?> params = const {},
    bool tolerateEmpty = false,
  ]) {
    // name/s 放 query 更贴近面板实际请求；表单体仅保留业务参数。
    return _client.post(
      pluginRoute,
      {'action': 'a', ...params},
      false,
      {'name': plugin, 's': method},
      tolerateEmpty,
    );
  }

  Future<Map<String, dynamic>> getSecurityScan() =>
      _map(warningRoute, {'action': 'get_list'});

  Future<List<dynamic>> getPhpVersions() =>
      _list(siteRoute, {'action': 'GetPHPVersion'});

  /// 站点列表。宝塔沿用 `/data?action=getData&table=sites` 的表格接口。
  Future<BaotaSitePage> searchSites({
    int page = 1,
    int limit = 1000,
    String search = '',
  }) async {
    final params = <String, Object?>{
      'action': 'getData',
      'table': 'sites',
      'p': page,
      'limit': limit,
      'type': -1,
      'order': 'id desc',
      if (search.trim().isNotEmpty) 'search': search.trim(),
    };
    final data = await _client.post(dataRoute, params);
    if (data is! Map) {
      throw const ApiFormatException('宝塔站点列表返回格式异常');
    }
    final rows = (data['data'] as List? ?? const [])
        .whereType<Map>()
        .map(Map<String, dynamic>.from)
        .toList(growable: false);
    return BaotaSitePage(
      rows: rows,
      total: _parseTotal(data['page']?.toString() ?? '') ?? rows.length,
      rawPage: data['page']?.toString() ?? '',
    );
  }

  Future<Map<String, dynamic>?> findSite(int id) async {
    final page = await searchSites(limit: 1000);
    for (final row in page.rows) {
      if (_asInt(row['id']) == id) return row;
    }
    return null;
  }

  Future<Map<String, dynamic>> getSiteDomains(int id) =>
      _map(siteRoute, {'action': 'GetSiteDomains', 'id': id});

  Future<Map<String, dynamic>> getSiteSsl(String siteName) =>
      _map(siteRoute, {'action': 'GetSSL', 'siteName': siteName});

  Future<Map<String, dynamic>> getSiteLogPaths(String siteName) async {
    final data = await _client.post(siteRoute, {
      'action': 'get_sites_log_path',
      'siteName': siteName,
    });
    if (data is Map) return Map<String, dynamic>.from(data);
    return {'path': data?.toString() ?? ''};
  }

  /// 访问日志。面板的 `GetSiteLogs` 只返回访问日志，没有 `logType` 参数。
  Future<dynamic> getSiteLogs(String siteName) {
    return _client.post(siteRoute, {
      'action': 'GetSiteLogs',
      'siteName': siteName,
    });
  }

  /// 错误日志走独立接口 `get_site_errlog`。
  Future<dynamic> getSiteErrorLog(String siteName) {
    return _client.post(siteRoute, {
      'action': 'get_site_errlog',
      'siteName': siteName,
    });
  }

  Future<Map<String, dynamic>> getSiteRunPath(int id) =>
      _map(siteRoute, {'action': 'GetSiteRunPath', 'id': id});

  Future<List<String>> getSiteIndex(int id) async {
    final data = await _client.post(siteRoute, {
      'action': 'GetIndex',
      'id': id,
    });
    if (data is String) {
      return data
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
    }
    if (data is List) {
      return data.map((item) => item.toString()).toList(growable: false);
    }
    return const [];
  }

  Future<Map<String, dynamic>> getSiteDirUserIni(int id, String path) =>
      _map(siteRoute, {'action': 'GetDirUserINI', 'id': id, 'path': path});

  Future<BaotaAddSiteResult> addSite({
    required String domain,
    required List<String> otherDomains,
    required String path,
    required String type,
    required String phpVersion,
    required int port,
    String remark = '',
    bool createFtp = false,
    bool createDatabase = false,
  }) async {
    final webname = jsonEncode({
      'domain': domain,
      'domainlist': otherDomains,
      'count': otherDomains.length,
    });
    final data = await _client.post(siteRoute, {
      'action': 'AddSite',
      'webname': webname,
      'path': path,
      'type': type,
      'version': phpVersion,
      'port': port,
      // 宝塔 v13 缺少 ps/type_id 会返回 404 且不创建站点，即使文档标为可选。
      'ps': remark,
      'type_id': 0,
      'ftp': createFtp ? 'true' : 'false',
      'sql': createDatabase ? 'true' : 'false',
      'codeing': 'utf8',
    }, true);
    return BaotaAddSiteResult.from(data);
  }

  Future<dynamic> siteStart({required int id, required String name}) {
    return _client.post(siteRoute, {
      'action': 'SiteStart',
      'id': id,
      'name': name,
    }, true);
  }

  Future<dynamic> siteStop({required int id, required String name}) {
    return _client.post(siteRoute, {
      'action': 'SiteStop',
      'id': id,
      'name': name,
    }, true);
  }

  Future<dynamic> deleteSite({required int id, required String name}) {
    return _client.post(siteRoute, {
      'action': 'DeleteSite',
      'id': id,
      'webname': name,
    }, true);
  }

  Future<dynamic> addDomain({
    required int id,
    required String webname,
    required String domain,
  }) {
    return _client.post(siteRoute, {
      'action': 'AddDomain',
      'id': id,
      'webname': webname,
      'domain': domain,
    }, true);
  }

  Future<dynamic> deleteDomain({
    required int id,
    required String webname,
    required String domain,
  }) {
    return _client.post(siteRoute, {
      'action': 'DelDomain',
      'id': id,
      'webname': webname,
      'domain': domain,
    }, true);
  }

  /// 站点当前 PHP 版本（`GetSitePHPVersion`）。
  Future<Map<String, dynamic>> getSitePhpVersion(String siteName) =>
      _map(siteRoute, {'action': 'GetSitePHPVersion', 'siteName': siteName});

  /// 切换站点 PHP 版本；`version` 为 `00`（静态）或 `74` 之类的面板版本号。
  Future<dynamic> setSitePhpVersion({
    required int id,
    required String siteName,
    required String version,
  }) {
    return _client.post(siteRoute, {
      'action': 'SetPHPVersion',
      'id': id,
      'siteName': siteName,
      'version': version,
    }, true);
  }

  /// 保存默认文档；面板要求逗号分隔的完整文件名。
  Future<dynamic> setSiteIndex(int id, List<String> files) {
    return _client.post(siteRoute, {
      'action': 'SetIndex',
      'id': id,
      'Index': files.join(','),
    }, true);
  }

  /// 设置站点运行目录；`runPath` 必须是 `/` 或 `/subdir`。
  Future<dynamic> setSiteRunPath(int id, String runPath) {
    return _client.post(siteRoute, {
      'action': 'SetSiteRunPath',
      'id': id,
      'runPath': runPath,
    }, true);
  }

  /// 站点流量限制：站点并发、单 IP 并发、限速 KB/s。
  Future<Map<String, dynamic>> getSiteLimitNet(int id) =>
      _map(siteRoute, {'action': 'GetLimitNet', 'id': id});

  Future<dynamic> setSiteLimitNet({
    required int id,
    required int perServer,
    required int perIp,
    required int rateKb,
  }) {
    return _client.post(siteRoute, {
      'action': 'SetLimitNet',
      'id': id,
      'perserver': perServer,
      'perip': perIp,
      'limit_rate': rateKb,
    }, true);
  }

  Future<dynamic> closeSiteLimitNet(int id) {
    return _client.post(siteRoute, {'action': 'CloseLimitNet', 'id': id}, true);
  }

  /// 站点是否启用了全局密码访问（`GetHasPwd`）。
  Future<bool> getSiteHasPwd(int id) async {
    final data = await _client.post(siteRoute, {
      'action': 'GetHasPwd',
      'id': id,
    });
    return data == true || data == 1 || '$data'.toLowerCase() == 'true';
  }

  /// 设置全局密码访问。宝塔会覆盖原有账号，密码限制 3-8 位。
  Future<dynamic> setSiteHasPwd({
    required int id,
    required String siteName,
    required String username,
    required String password,
  }) {
    return _client.post(siteRoute, {
      'action': 'SetHasPwd',
      'id': id,
      'siteName': siteName,
      'username': username,
      'password': password,
    }, true);
  }

  Future<dynamic> closeSiteHasPwd({required int id, required String siteName}) {
    return _client.post(siteRoute, {
      'action': 'CloseHasPwd',
      'id': id,
      'siteName': siteName,
    }, true);
  }

  /// 站点重定向列表。
  Future<List<BaotaRedirectRule>> getSiteRedirects(String siteName) async {
    final data = await _client.post(siteRoute, {
      'action': 'GetRedirectList',
      'sitename': siteName,
    });
    return BaotaRedirectRule.listFromJson(data);
  }

  /// 新建站点重定向。面板要求规则名 3-15 个字符。
  Future<dynamic> createSiteRedirect({
    required String siteName,
    required String name,
    required String targetUrl,
    String path = '/',
    List<String>? domains,
    bool permanent = false,
    bool keepPath = false,
    String mode = 'path',
  }) {
    return _client.post(siteRoute, {
      'action': 'CreateRedirect',
      'sitename': siteName,
      'redirectname': name,
      'tourl': targetUrl,
      'redirectdomain': jsonEncode(domains ?? [siteName]),
      'redirectpath': path,
      'redirecttype': mode,
      'type': permanent ? '1' : '0',
      'domainorpath': mode,
      'holdpath': keepPath ? '1' : '0',
    }, true);
  }

  /// 修改站点重定向；规则由 [name] 定位。
  Future<dynamic> updateSiteRedirect({
    required String siteName,
    required String name,
    required String targetUrl,
    String path = '/',
    List<String>? domains,
    bool permanent = false,
    bool keepPath = false,
    String mode = 'path',
  }) {
    return _client.post(siteRoute, {
      'action': 'ModifyRedirect',
      'sitename': siteName,
      'redirectname': name,
      'tourl': targetUrl,
      'redirectdomain': jsonEncode(domains ?? [siteName]),
      'redirectpath': path,
      'redirecttype': mode,
      'type': permanent ? '1' : '0',
      'domainorpath': mode,
      'holdpath': keepPath ? '1' : '0',
    }, true);
  }

  Future<dynamic> deleteSiteRedirect({
    required String siteName,
    required String name,
  }) {
    return _client.post(siteRoute, {
      'action': 'DeleteRedirect',
      'sitename': siteName,
      'redirectname': name,
    }, true);
  }

  /// 站点反向代理列表。
  Future<List<BaotaProxyRule>> getSiteProxies(String siteName) async {
    final data = await _client.post(siteRoute, {
      'action': 'GetProxyList',
      'sitename': siteName,
    });
    return BaotaProxyRule.listFromJson(data);
  }

  /// 新建站点反向代理。
  Future<dynamic> createSiteProxy({
    required String siteName,
    required String name,
    required String path,
    required String targetUrl,
  }) {
    return _client.post(siteRoute, {
      'action': 'CreateProxy',
      'sitename': siteName,
      'proxyname': name,
      'proxydir': path,
      'proxysite': targetUrl,
      'type': '1',
      'cache': '0',
      'cachetime': '0',
      'todomain': siteName,
      'subfilter': '[]',
      'advanced': '0',
    }, true);
  }

  /// 删除站点反向代理；面板实际动作名为 `RemoveProxy`。
  Future<dynamic> deleteSiteProxy({
    required String siteName,
    required String name,
  }) {
    return _client.post(siteRoute, {
      'action': 'RemoveProxy',
      'sitename': siteName,
      'proxyname': name,
    }, true);
  }

  /// 修改站点反向代理的路径/后端地址。
  Future<dynamic> updateSiteProxy({
    required String siteName,
    required String name,
    required String path,
    required String targetUrl,
  }) {
    return _client.post(siteRoute, {
      'action': 'ModifyProxy',
      'sitename': siteName,
      'proxyname': name,
      'proxydir': path,
      'proxysite': targetUrl,
      'type': '1',
      'cache': '0',
      'cachetime': '0',
      'todomain': siteName,
      'subfilter': '[]',
      'advanced': '0',
    }, true);
  }

  Future<Map<String, dynamic>> getFileBody(String path) async {
    final data = await _client.post(filesRoute, {
      'action': 'GetFileBody',
      'path': path,
    }, true);
    if (data is Map) return Map<String, dynamic>.from(data);
    return {'data': data?.toString() ?? ''};
  }

  Future<dynamic> saveFileBody(String path, String content) {
    return _client.post(filesRoute, {
      'action': 'SaveFileBody',
      'path': path,
      'data': content,
    }, true);
  }

  Future<dynamic> serviceAdmin({required String name, required String type}) {
    return _client.post(systemRoute, {
      'action': 'ServiceAdmin',
      'name': name,
      'type': type,
    }, true);
  }

  Future<dynamic> closeSsl(String siteName) {
    return _client.post(siteRoute, {
      'action': 'CloseSSLConf',
      'siteName': siteName,
      'updateOf': '1',
    }, true);
  }

  /// 部署自定义 PEM 证书并开启 HTTPS。
  ///
  /// 面板把保存证书（`SetSSL`）和启用 HTTPS（`SetSSLConf`）拆成两个动作；
  /// 两步都成功才算部署完成。证书链校验失败时面板会返回具体原因。
  Future<void> deploySiteSsl({
    required String siteName,
    required String certificate,
    required String privateKey,
  }) async {
    await _client.post(siteRoute, {
      'action': 'SetSSL',
      'siteName': siteName,
      // 官方参数名：`key` 是私钥，`csr` 是证书。
      'key': privateKey,
      'csr': certificate,
    }, true);
    await _client.post(siteRoute, {
      'action': 'SetSSLConf',
      'siteName': siteName,
    }, true);
  }

  /// 开启/关闭 HTTP → HTTPS 强制跳转；开启前提是已部署证书。
  Future<void> setSiteHttpToHttps({
    required String siteName,
    required bool enabled,
  }) {
    return _client.post(siteRoute, {
      'action': enabled ? 'HttpToHttps' : 'CloseToHttps',
      'siteName': siteName,
    }, true);
  }

  /// 删除站点后用于确认操作是否真的生效。宝塔部分版本成功时仍返回
  /// HTML 404，不能只依赖响应体。
  Future<bool> siteExists(int id) async {
    final page = await searchSites(limit: 1000);
    return page.rows.any((row) => _asInt(row['id']) == id);
  }

  static int? _parseTotal(String page) {
    final match = RegExp(r'共\s*(\d+)\s*条').firstMatch(page);
    if (match != null) return int.tryParse(match.group(1)!);
    final english = RegExp(
      r'(\d+)\s*(?:items|records)',
      caseSensitive: false,
    ).firstMatch(page);
    return english == null ? null : int.tryParse(english.group(1)!);
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }
}

class BaotaSitePage {
  const BaotaSitePage({
    required this.rows,
    required this.total,
    required this.rawPage,
  });

  final List<Map<String, dynamic>> rows;
  final int total;
  final String rawPage;
}

/// 宝塔 `AddSite` 的返回结果。
///
/// `siteStatus` 表示站点本身是否创建成功；`ftpStatus` / `databaseStatus`
/// 是宝塔在同一请求里创建附加资源的结果。部分版本不返回这些字段，
/// 因此使用可空类型区分「未提供」和「失败」。
class BaotaAddSiteResult {
  const BaotaAddSiteResult({
    this.siteId = 0,
    this.siteStatus = true,
    this.ftpStatus,
    this.databaseStatus,
    this.message = '',
  });

  final int siteId;
  final bool siteStatus;
  final bool? ftpStatus;
  final bool? databaseStatus;
  final String message;

  factory BaotaAddSiteResult.from(dynamic payload) {
    if (payload is! Map) return const BaotaAddSiteResult();
    final map = Map<String, dynamic>.from(payload);
    return BaotaAddSiteResult(
      siteId: BaotaApi._asInt(map['siteId'] ?? map['site_id']),
      siteStatus: _asBool(map['siteStatus']) ?? true,
      ftpStatus: _asBool(map['ftpStatus']),
      databaseStatus: _asBool(map['databaseStatus']),
      message: map['msg']?.toString().trim() ?? '',
    );
  }

  static bool? _asBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return null;
  }
}
