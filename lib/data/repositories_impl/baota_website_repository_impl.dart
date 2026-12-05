import 'package:dio/dio.dart';

import '../../core/network/network_exceptions.dart';
import '../../domain/repositories/website_repository.dart';
import '../api/baota_api.dart';
import '../baota/baota_website_mapper.dart';
import '../dto/common/page_result.dart';
import '../dto/website/openresty_performance_dto.dart';
import '../dto/website/openresty_status_dto.dart';
import '../dto/website/ssl_manage_dtos.dart';
import '../dto/website/website_acme_account_dto.dart';
import '../dto/website/website_auth_dto.dart';
import '../dto/website/website_auth_req.dart';
import '../dto/website/website_config_file_dto.dart';
import '../dto/website/website_cors_dto.dart';
import '../dto/website/website_create_metadata.dart';
import '../dto/website/website_create_req.dart';
import '../dto/website/website_detail_dto.dart';
import '../dto/website/website_dir_dto.dart';
import '../dto/website/website_domain_req.dart';
import '../dto/website/website_dto.dart';
import '../dto/website/website_group_dto.dart';
import '../dto/website/website_https_dto.dart';
import '../dto/website/website_index_config_dto.dart';
import '../dto/website/website_leech_dto.dart';
import '../dto/website/website_limit_config_dto.dart';
import '../dto/website/website_log_dto.dart';
import '../dto/website/website_proxy_dto.dart';
import '../dto/website/website_real_ip_dto.dart';
import '../dto/website/website_redirect_dto.dart';
import '../dto/website/website_resource_dto.dart';
import '../dto/website/website_search_req.dart';
import '../dto/website/website_ssl_dto.dart';
import '../dto/website/website_update_req.dart';

/// 宝塔面板的网站仓库。
///
/// 已接入：列表/搜索/分页、详情、创建（静态/PHP）、启停、删除、域名、
/// SSL 查询、日志、HTTPS 关闭。其余 1Panel 专属配置明确抛出
/// [PanelCapabilityException]，UI 由能力矩阵提前隐藏，不出现可点击的空页面。
class BaotaWebsiteRepository implements WebsiteRepository {
  BaotaWebsiteRepository(this._api);

  final BaotaApi _api;

  /// 宝塔 AddSite 可以创建静态站点或 PHP 站点；反向代理/隧道由
  /// 1Panel 专属流程处理，不能静默降级成 PHP 站点。
  static const _supportedCreateTypes = {'static', 'deployment', 'runtime'};

  /// 宝塔域名没有数字 id，`deleteDomain` 只有 domainId 入参；这里记录
  /// `listDomains` 返回的映射，域名面板先列表后删除，因此可恢复真实域名。
  final Map<int, ({int siteId, String domain})> _domainIndex = {};

  @override
  Future<PageResult<WebsiteDto>> searchWebsites(WebsiteSearchReq req) async {
    final page = await _api.searchSites(
      page: req.page,
      limit: req.pageSize,
      search: req.name,
    );
    var items = page.rows.map(BaotaWebsiteMapper.toWebsite).toList();
    if (req.type.isNotEmpty) {
      items = items.where((item) => item.type == req.type).toList();
    }
    return PageResult<WebsiteDto>(total: page.total, items: items);
  }

  @override
  Future<WebsiteDetailDto> getWebsite(int id) async {
    final row = await _requireSite(id);
    final website = BaotaWebsiteMapper.toWebsite(row);
    Map<String, dynamic>? domains;
    Map<String, dynamic>? ssl;
    var logBasePath = '';
    try {
      domains = await _api.getSiteDomains(id);
    } catch (_) {
      domains = null;
    }
    try {
      ssl = await _api.getSiteSsl(website.primaryDomain);
    } catch (_) {
      ssl = null;
    }
    try {
      logBasePath = BaotaWebsiteMapper.logPathFrom(
        await _api.getSiteLogPaths(website.primaryDomain),
      );
    } catch (_) {
      logBasePath = '';
    }
    return BaotaWebsiteMapper.toDetail(
      website,
      domainsJson: domains,
      sslJson: ssl,
      logBasePath: logBasePath,
    );
  }

  @override
  Future<void> createWebsite(WebsiteCreateReq req) async {
    final domain = req.domains.isNotEmpty
        ? req.domains.first.domain.trim()
        : req.alias.trim();
    if (domain.isEmpty) {
      throw const ApiBusinessException(400, '网站域名不能为空');
    }
    if (!_supportedCreateTypes.contains(req.type)) {
      throw _unsupported('websiteAdvanced', '创建 ${req.type} 网站');
    }
    // 宝塔 AddSite 不接收这些参数；显式拒绝，避免表单看似成功但配置丢失。
    if (req.enableSSL || req.websiteSSLID > 0 || req.acmeAccountID > 0) {
      throw _unsupported('websiteSsl', '创建站点时同时配置 SSL');
    }
    if (req.createDb) {
      throw _unsupported('databases', '创建站点时同时创建数据库');
    }
    if (req.ipv6) {
      throw _unsupported('websiteAdvanced', '创建站点时同时添加 IPv6 域名');
    }
    if (req.runtimeID > 0) {
      throw _unsupported('phpRuntime', '指定 1Panel 运行环境创建站点');
    }
    if (req.enableFtp &&
        (req.ftpUser.trim().isNotEmpty || req.ftpPassword.trim().isNotEmpty)) {
      throw _unsupported('websiteAdvanced', '自定义 FTP 账号');
    }

    final otherDomains = [
      for (final item in req.domains.skip(1))
        if (item.domain.trim().isNotEmpty) item.domain.trim(),
    ];
    final isStatic = req.type == 'static';
    final phpVersion = isStatic ? '00' : await _defaultPhpVersion();
    final path = req.siteDir.trim().isNotEmpty
        ? req.siteDir.trim()
        : '/www/wwwroot/$domain';

    // 记录创建前的同域名站点：AddSite 可能以 404 表示「已存在」，
    // 若 404 后只查到这一旧行，不能当作本次创建成功。
    final existing = await _siteRowByDomain(domain);
    final existingId = existing == null ? null : _asInt(existing['id']);

    BaotaAddSiteResult? result;
    try {
      result = await _api.addSite(
        domain: domain,
        otherDomains: otherDomains,
        path: path,
        type: isStatic ? '' : 'PHP',
        phpVersion: phpVersion,
        port: req.port <= 0 ? 80 : req.port,
        remark: req.remark,
        createFtp: req.enableFtp,
        createDatabase: false,
      );
      if (!result.siteStatus) {
        throw ApiBusinessException(
          400,
          result.message.isEmpty ? '宝塔创建站点失败' : result.message,
        );
      }
      if (existingId != null &&
          result.siteId > 0 &&
          result.siteId == existingId) {
        throw _duplicateDomain(domain, existingId);
      }
    } on AppNetworkException catch (error) {
      if (error.statusCode != 404) rethrow;
      // 部分宝塔版本创建成功仍返回 404/空响应，以列表回查为准。
      result = null;
    }

    // 无论响应是否成功都回查站点列表，确认出现的是本次新建的站点。
    final created = await _waitForNewSite(domain, existingId: existingId);
    if (created == null) {
      throw existingId == null
          ? const ApiBusinessException(400, '宝塔创建站点后未能在站点列表中找到该站点，请刷新后确认')
          : _duplicateDomain(domain, existingId);
    }
    if (req.enableFtp && result?.ftpStatus == false) {
      final siteId = result!.siteId > 0 ? result.siteId : _asInt(created['id']);
      throw ApiBusinessException(
        400,
        '站点已创建（#$siteId），但宝塔未能自动创建 FTP 账号，请到宝塔面板检查 FTP 服务；无需重复创建站点。',
        errorCode: 'SITE_CREATED_AUX_FAILED',
      );
    }
  }

  @override
  Future<void> operateWebsite(int id, String operate) async {
    final row = await _requireSite(id);
    final name = _siteName(row);
    switch (operate) {
      case 'start':
        await _api.siteStart(id: id, name: name);
      case 'stop':
        await _api.siteStop(id: id, name: name);
      default:
        throw _unsupported('websiteStartStop', '网站操作 $operate');
    }
  }

  @override
  Future<void> deleteWebsite(
    int id, {
    bool deleteApp = false,
    bool deleteBackup = false,
    bool forceDelete = false,
    bool deleteDB = false,
  }) async {
    final row = await _api.findSite(id);
    if (row == null) return;
    try {
      await _api.deleteSite(id: id, name: _siteName(row));
    } on AppNetworkException catch (error) {
      // 与创建相同，部分版本删除成功仍返回 404 / 空响应。
      if (error.statusCode != 404) rethrow;
    }
    if (await _api.siteExists(id)) {
      throw const ApiBusinessException(400, '宝塔未删除该站点，请确认站点名称后重试');
    }
  }

  @override
  Future<List<WebsiteDomainDto>> listDomains(int websiteId) async {
    final row = await _requireSite(websiteId);
    final website = BaotaWebsiteMapper.toWebsite(row);
    final json = await _api.getSiteDomains(websiteId);
    final detail = BaotaWebsiteMapper.toDetail(website, domainsJson: json);
    for (final domain in detail.domains) {
      _domainIndex[domain.id] = (siteId: websiteId, domain: domain.domain);
    }
    return detail.domains;
  }

  @override
  Future<void> addDomains(int websiteId, List<WebsiteDomainReq> domains) async {
    final row = await _requireSite(websiteId);
    final mainName = _siteName(row);
    for (final domain in domains) {
      final name = domain.domain.trim();
      if (name.isEmpty) continue;
      await _api.addDomain(id: websiteId, webname: mainName, domain: name);
    }
  }

  @override
  Future<void> deleteDomain(int domainId) async {
    final entry = _domainIndex[domainId];
    if (entry == null) {
      throw const PanelCapabilityException(
        '域名信息已过期，请重新打开域名列表后再删除',
        capability: 'websiteDomains',
      );
    }
    final row = await _requireSite(entry.siteId);
    await _api.deleteDomain(
      id: entry.siteId,
      webname: _siteName(row),
      domain: entry.domain,
    );
    _domainIndex.remove(domainId);
  }

  @override
  Future<void> updateDomainSsl(int domainId, bool ssl) {
    throw _unsupported('websiteSsl', '单独为域名切换 SSL');
  }

  @override
  Future<WebsiteDirDto> getWebsiteDir(int websiteId) async {
    final row = await _requireSite(websiteId);
    final path = row['path']?.toString() ?? '';
    return WebsiteDirDto(
      dirs: path.isEmpty ? const [] : [path],
      user: 'www',
      userGroup: 'www',
      msg: '',
    );
  }

  @override
  Future<WebsiteIndexConfigDto> getWebsiteIndexConfig(int websiteId) async {
    final files = await _api.getSiteIndex(websiteId);
    return WebsiteIndexConfigDto(enable: true, indexFiles: files);
  }

  @override
  Future<WebsiteLogFileDto> readWebsiteLog(
    int websiteId,
    WebsiteLogType type,
  ) async {
    final row = await _requireSite(websiteId);
    final domain = _siteName(row);
    dynamic payload;
    try {
      payload = type == WebsiteLogType.access
          ? await _api.getSiteLogs(domain)
          : await _api.getSiteErrorLog(domain);
    } catch (error) {
      if (error is ApiBusinessException) {
        payload = const <String, dynamic>{};
      } else {
        rethrow;
      }
    }
    final lines = BaotaWebsiteMapper.logLines(payload);
    var basePath = '';
    try {
      basePath = BaotaWebsiteMapper.logPathFrom(
        await _api.getSiteLogPaths(domain),
      );
    } catch (_) {
      basePath = '';
    }
    final suffix = type == WebsiteLogType.access
        ? '$domain.log'
        : '$domain.error.log';
    final path = basePath.isEmpty
        ? ''
        : '${basePath.endsWith('/') ? basePath : '$basePath/'}$suffix';
    return WebsiteLogFileDto(
      end: true,
      path: path,
      total: lines.length,
      taskStatus: '',
      lines: lines,
      scope: 'tail',
      totalLines: lines.length,
    );
  }

  @override
  Future<WebsiteHttpsDto> getWebsiteHttps(int websiteId) async {
    final row = await _requireSite(websiteId);
    final website = BaotaWebsiteMapper.toWebsite(row);
    Map<String, dynamic>? ssl;
    try {
      ssl = await _api.getSiteSsl(website.primaryDomain);
    } catch (_) {
      ssl = null;
    }
    return BaotaWebsiteMapper.toHttps(website, ssl);
  }

  @override
  Future<void> updateWebsiteHttps(
    int websiteId,
    Map<String, dynamic> req,
  ) async {
    if (req['enable'] == false) {
      final row = await _requireSite(websiteId);
      await _api.closeSsl(_siteName(row));
      return;
    }
    throw _unsupported('websiteSsl', '宝塔面板申请/部署证书');
  }

  @override
  Future<List<WebsiteGroupDto>> searchWebsiteGroups() async => const [];

  @override
  Future<WebsiteCreateMetadata> getCreateMetadata() async {
    var root = '/www/wwwroot';
    try {
      final config = await _api.getConcifInfo();
      final configured = config['sites_path']?.toString().trim();
      if (configured != null && configured.isNotEmpty) root = configured;
    } catch (_) {
      // 读取失败时使用宝塔默认站点目录。
    }
    return WebsiteCreateMetadata(
      websiteRootDir: root,
      groups: const [],
      sitesRootDirOverride: root,
    );
  }

  @override
  Future<List<WebsiteAcmeAccountDto>> searchAcmeAccounts() async => const [
    WebsiteAcmeAccountDto.manual(),
  ];

  @override
  Future<List<WebsiteSslDto>> listWebsiteSsl(int acmeAccountId) async =>
      const [];

  @override
  Future<List<WebsiteResourceDto>> getWebsiteResources(int websiteId) async =>
      const [];

  @override
  Future<List<WebsiteDatabaseDto>> getWebsiteDatabases() async => const [];

  @override
  Future<OpenRestyStatusDto> getOpenRestyStatus() async {
    return const OpenRestyStatusDto(
      active: 0,
      accepts: 0,
      handled: 0,
      requests: 0,
      reading: 0,
      writing: 0,
      waiting: 0,
    );
  }

  @override
  Future<List<OpenRestyPerformanceItemDto>> getOpenRestyPerformance() async =>
      const [];

  @override
  Future<PageResult<SslManageDto>> searchSsl(Map<String, dynamic> req) async =>
      const PageResult<SslManageDto>(total: 0, items: []);

  @override
  Future<PageResult<WebsiteAcmeAccountDto>> searchAcmeAccountsPaged(
    Map<String, dynamic> req,
  ) async => const PageResult<WebsiteAcmeAccountDto>(total: 0, items: []);

  @override
  Future<PageResult<DnsAccountDto>> searchDnsAccounts(
    Map<String, dynamic> req,
  ) async => const PageResult<DnsAccountDto>(total: 0, items: []);

  @override
  Future<PageResult<CaDto>> searchCaAccounts(Map<String, dynamic> req) async =>
      const PageResult<CaDto>(total: 0, items: []);

  // ---------------------------------------------------------------------------
  // 以下为 1Panel 专属能力；宝塔适配层暂未实现，统一抛出可展示的能力异常。
  // ---------------------------------------------------------------------------

  @override
  Future<void> updateOpenRestyPerformance(Map<String, String> params) =>
      throw _unsupported('openResty', 'OpenResty 性能调整');

  @override
  Future<WebsiteConfigFileDto> getOpenRestyConfig() =>
      throw _unsupported('openResty', 'OpenResty 主配置');

  @override
  Future<void> updateOpenRestyConfig(String content) =>
      throw _unsupported('openResty', 'OpenResty 主配置');

  @override
  Future<void> createWebsiteGroup(WebsiteGroupDto group) =>
      throw _unsupported('websiteGroups', '网站分组');

  @override
  Future<void> updateWebsiteGroup(WebsiteGroupDto group) =>
      throw _unsupported('websiteGroups', '网站分组');

  @override
  Future<void> deleteWebsiteGroup(int id) =>
      throw _unsupported('websiteGroups', '网站分组');

  @override
  Future<void> updateWebsiteSiteDir(int websiteId, String siteDir) =>
      throw _unsupported('websiteAdvanced', '修改网站目录');

  @override
  Future<void> updateWebsiteDirPermission(
    int websiteId, {
    required String user,
    required String group,
  }) => throw _unsupported('websiteAdvanced', '网站目录权限');

  @override
  Future<void> updateWebsiteIndexConfig(
    int websiteId,
    List<String> indexFiles,
  ) => throw _unsupported('websiteAdvanced', '默认文档');

  @override
  Future<WebsiteLimitConfigDto> getWebsiteLimitConfig(int websiteId) =>
      throw _unsupported('websiteAdvanced', '流量限制');

  @override
  Future<void> updateWebsiteLimitConfig(
    int websiteId, {
    required bool enable,
    required int perServerLimit,
    required int perIpLimit,
    required int rateKb,
  }) => throw _unsupported('websiteAdvanced', '流量限制');

  @override
  Future<List<WebsiteProxyDto>> listWebsiteProxies(int websiteId) =>
      throw _unsupported('websiteAdvanced', '反向代理');

  @override
  Future<void> updateWebsiteProxy(Map<String, dynamic> payload) =>
      throw _unsupported('websiteAdvanced', '反向代理');

  @override
  Future<void> deleteWebsiteProxy(int websiteId, String name) =>
      throw _unsupported('websiteAdvanced', '反向代理');

  @override
  Future<void> updateWebsiteProxyStatus(
    int websiteId,
    String name,
    String status,
  ) => throw _unsupported('websiteAdvanced', '反向代理');

  @override
  Future<void> updateWebsiteProxyFile(
    int websiteId,
    String name,
    String content,
  ) => throw _unsupported('websiteAdvanced', '反向代理');

  @override
  Future<WebsiteAuthDto> getWebsiteAuth(int websiteId) =>
      throw _unsupported('websiteAdvanced', '密码访问');

  @override
  Future<List<WebsitePathAuthItemDto>> listWebsitePathAuths(int websiteId) =>
      throw _unsupported('websiteAdvanced', '路径密码访问');

  @override
  Future<void> updateWebsiteAuth(WebsiteAuthUpdateReq req) =>
      throw _unsupported('websiteAdvanced', '密码访问');

  @override
  Future<void> updateWebsitePathAuth(WebsitePathAuthUpdateReq req) =>
      throw _unsupported('websiteAdvanced', '路径密码访问');

  @override
  Future<WebsiteConfigFileDto> getWebsiteConfig(int websiteId) =>
      throw _unsupported('websiteConfig', '网站配置文件');

  @override
  Future<void> updateWebsiteConfig(int websiteId, String content) =>
      throw _unsupported('websiteConfig', '网站配置文件');

  @override
  Future<void> updateWebsite(WebsiteUpdateReq req) =>
      throw _unsupported('websiteAdvanced', '修改网站信息');

  @override
  Future<void> operateWebsiteLog(
    int websiteId, {
    required WebsiteLogType type,
    required String operate,
  }) => throw _unsupported('websiteLogs', '日志开关');

  @override
  Future<WebsiteLeechDto> getWebsiteLeech(int websiteId) =>
      throw _unsupported('websiteAdvanced', '防盗链');

  @override
  Future<void> updateWebsiteLeech(WebsiteLeechUpdateReq req) =>
      throw _unsupported('websiteAdvanced', '防盗链');

  @override
  Future<WebsiteRealIpDto> getWebsiteRealIp(int websiteId) =>
      throw _unsupported('websiteAdvanced', '真实 IP');

  @override
  Future<void> updateWebsiteRealIp(WebsiteRealIpDto req) =>
      throw _unsupported('websiteAdvanced', '真实 IP');

  @override
  Future<WebsiteCorsDto> getWebsiteCors(int websiteId) =>
      throw _unsupported('websiteAdvanced', '跨域');

  @override
  Future<void> updateWebsiteCors(WebsiteCorsDto req) =>
      throw _unsupported('websiteAdvanced', '跨域');

  @override
  Future<String> getRewriteContent(int websiteId, String name) =>
      throw _unsupported('websiteAdvanced', '伪静态');

  @override
  Future<List<String>> getCustomRewriteTemplates() =>
      throw _unsupported('websiteAdvanced', '伪静态');

  @override
  Future<void> updateRewrite(int websiteId, String name, String content) =>
      throw _unsupported('websiteAdvanced', '伪静态');

  @override
  Future<void> manageCustomRewrite({
    required String name,
    required String operate,
    String? content,
  }) => throw _unsupported('websiteAdvanced', '伪静态');

  @override
  Future<List<WebsiteRedirectDto>> getWebsiteRedirects(int websiteId) =>
      throw _unsupported('websiteAdvanced', '重定向');

  @override
  Future<void> updateWebsiteRedirect(Map<String, dynamic> req) =>
      throw _unsupported('websiteAdvanced', '重定向');

  @override
  Future<void> saveWebsiteRedirectFile(
    int websiteId,
    String name,
    String content,
  ) => throw _unsupported('websiteAdvanced', '重定向');

  @override
  Future<SslManageDto> getSsl(int id) =>
      throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<void> createSsl(SslCreateReq req) =>
      throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<void> updateSsl(SslUpdateReq req) =>
      throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<void> deleteSsl(List<int> ids) =>
      throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<void> obtainSsl(int id) => throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<List<SslResolveDto>> resolveSsl(int acmeId, int sslId) =>
      throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<void> uploadSsl({
    required String type,
    String? certificate,
    String? privateKey,
    String? certificatePath,
    String? privateKeyPath,
    String? description,
    int? domainId,
    int? websiteSSLId,
  }) => throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<void> uploadSslByFile({
    required String certificatePath,
    required String privateKeyPath,
    String? description,
    int? websiteSSLId,
  }) => throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<Response<dynamic>> downloadSsl(int id) =>
      throw _unsupported('sslManage', 'SSL 证书管理');

  @override
  Future<void> createAcmeAccount(AcmeAccountCreateReq req) =>
      throw _unsupported('sslManage', 'ACME 账号');

  @override
  Future<void> updateAcmeAccount(Map<String, dynamic> req) =>
      throw _unsupported('sslManage', 'ACME 账号');

  @override
  Future<void> deleteAcmeAccount(int id) =>
      throw _unsupported('sslManage', 'ACME 账号');

  @override
  Future<void> createDnsAccount(DnsAccountCreateReq req) =>
      throw _unsupported('sslManage', 'DNS 账号');

  @override
  Future<void> updateDnsAccount(Map<String, dynamic> req) =>
      throw _unsupported('sslManage', 'DNS 账号');

  @override
  Future<void> deleteDnsAccount(int id) =>
      throw _unsupported('sslManage', 'DNS 账号');

  @override
  Future<CaDto> getCaDetail(int id) => throw _unsupported('sslManage', '自签 CA');

  @override
  Future<void> createCa(CaCreateReq req) =>
      throw _unsupported('sslManage', '自签 CA');

  @override
  Future<void> obtainCa(CaObtainReq req) =>
      throw _unsupported('sslManage', '自签 CA');

  @override
  Future<void> renewCa(int sslId) => throw _unsupported('sslManage', '自签 CA');

  @override
  Future<void> deleteCa(int id) => throw _unsupported('sslManage', '自签 CA');

  @override
  Future<Response<dynamic>> downloadCa(int id) =>
      throw _unsupported('sslManage', '自签 CA');

  @override
  Future<void> switchPhpVersion(int websiteId, int runtimeId) =>
      throw _unsupported('phpRuntime', '切换 PHP 版本');

  @override
  Future<void> changeWebsiteDatabase(WebsiteChangeDatabaseReq req) =>
      throw _unsupported('websiteAdvanced', '更换网站数据库');

  Future<Map<String, dynamic>> _requireSite(int id) async {
    final row = await _api.findSite(id);
    if (row == null) {
      throw ApiBusinessException(404, '宝塔面板中不存在站点 #$id');
    }
    return row;
  }

  Future<Map<String, dynamic>?> _siteRowByDomain(String domain) async {
    final page = await _api.searchSites(search: domain, limit: 50);
    for (final row in page.rows) {
      if (_siteName(row) == domain) return row;
    }
    return null;
  }

  /// 创建后回查站点，给面板一点落库时间。
  ///
  /// 只接受本次新建的行：若同域名在创建前已存在站点，必须出现不同的
  /// 站点 id 才算成功，避免把 404 或重复域名误判为创建成功。
  Future<Map<String, dynamic>?> _waitForNewSite(
    String domain, {
    required int? existingId,
  }) async {
    for (var attempt = 0; attempt < 4; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
      final page = await _api.searchSites(search: domain, limit: 50);
      for (final row in page.rows) {
        if (_siteName(row) != domain) continue;
        final id = _asInt(row['id']);
        if (existingId == null || id != existingId) return row;
      }
    }
    return null;
  }

  ApiBusinessException _duplicateDomain(String domain, int existingId) {
    return ApiBusinessException(
      400,
      '宝塔未创建新站点：域名 $domain 已被站点 #$existingId 使用，请修改域名或先删除原站点',
    );
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }

  Future<String> _defaultPhpVersion() async {
    try {
      final versions = await _api.getPhpVersions();
      for (final item in versions.whereType<Map>()) {
        final version = item['version']?.toString() ?? '';
        final enabled = item['status'] != false && item['status'] != 0;
        if (enabled && version.isNotEmpty && version != '00') return version;
      }
    } catch (_) {
      // 读不到版本列表时使用常见默认版本。
    }
    return '82';
  }

  String _siteName(Map<String, dynamic> row) {
    final name = row['name']?.toString().trim() ?? '';
    if (name.isNotEmpty) return name;
    return row['rname']?.toString().trim() ?? '';
  }

  PanelCapabilityException _unsupported(String capability, String label) {
    return PanelCapabilityException(
      '宝塔面板暂不支持「$label」，请到宝塔面板中操作',
      capability: capability,
    );
  }
}
