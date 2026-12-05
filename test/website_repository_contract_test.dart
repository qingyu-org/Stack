import 'dart:convert';
import 'dart:io' hide HttpException;

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/core/network/dio_client.dart';
import 'package:featherstack/core/network/network_exceptions.dart';
import 'package:featherstack/data/api/baota_api.dart';
import 'package:featherstack/data/api/website_api.dart';
import 'package:featherstack/data/baota/baota_website_mapper.dart';
import 'package:featherstack/data/dto/website/website_create_req.dart';
import 'package:featherstack/data/dto/website/website_domain_req.dart';
import 'package:featherstack/data/dto/website/website_log_dto.dart';
import 'package:featherstack/data/dto/website/website_search_req.dart';
import 'package:featherstack/data/repositories_impl/baota_website_repository_impl.dart';

/// 网站接口合约测试。
///
/// 1Panel 侧固定 `/api/v2/websites/*` 路径与 JSON 包络，宝塔侧固定
/// `POST /<module>` + `action` 表单。这里用本地 HTTP 服务记录真实请求，
/// 防止适配层改动时悄悄改掉任一面板的合约。
void main() {
  group('1Panel website API contract', () {
    late HttpServer server;
    late DioClient client;
    late WebsiteApi api;
    late Future<void> listener;
    final requests =
        <({String method, String path, Map<String, dynamic>? body})>[];

    setUp(() async {
      requests.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      listener = () async {
        await for (final request in server) {
          final raw = await utf8.decoder.bind(request).join();
          final body = raw.isEmpty
              ? null
              : jsonDecode(raw) as Map<String, dynamic>;
          requests.add((
            method: request.method,
            path: request.uri.path,
            body: body,
          ));
          request.response.headers.contentType = ContentType.json;
          dynamic data;
          if (request.uri.path == '/api/v2/websites/search') {
            data = {
              'total': 1,
              'items': [
                {
                  'id': 7,
                  'primaryDomain': 'demo.example.com',
                  'status': 'Running',
                },
              ],
            };
          } else if (request.uri.path == '/api/v2/websites/domains/7') {
            data = [
              {
                'id': 11,
                'domain': 'demo.example.com',
                'port': 80,
                'ssl': false,
              },
            ];
          }
          request.response.write(jsonEncode({'code': 200, 'data': data}));
          await request.response.close();
        }
      }();
      client = DioClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        apiKey: 'test-key',
        userAgent: 'MonoDash-Test',
      );
      api = WebsiteApi(client);
    });

    tearDown(() async {
      client.dispose();
      await server.close(force: true);
      await listener;
    });

    test('uses the documented paths and payloads', () async {
      final result = await api.searchWebsites(
        const WebsiteSearchReq(page: 2, pageSize: 10, name: 'demo'),
      );
      expect(result.total, 1);
      expect(result.items.single.primaryDomain, 'demo.example.com');

      await api.createWebsite(
        const WebsiteCreateReq(
          alias: 'demo',
          type: 'static',
          domains: [WebsiteDomainReq(domain: 'demo.example.com')],
        ),
      );
      await api.operateWebsite(7, 'stop');
      await api.deleteWebsite(7);
      final domains = await api.listDomains(7);
      expect(domains.single.id, 11);
      await api.addDomains(7, const [
        WebsiteDomainReq(domain: 'b.example.com'),
      ]);
      await api.updateDomainSsl(11, true);
      await api.deleteDomain(11);

      expect(requests.map((item) => '${item.method} ${item.path}').toList(), [
        'POST /api/v2/websites/search',
        'POST /api/v2/websites',
        'POST /api/v2/websites/operate',
        'POST /api/v2/websites/del',
        'GET /api/v2/websites/domains/7',
        'POST /api/v2/websites/domains',
        'POST /api/v2/websites/domains/update',
        'POST /api/v2/websites/domains/del',
      ]);

      expect(requests[0].body?['page'], 2);
      expect(requests[0].body?['pageSize'], 10);
      expect(requests[0].body?['name'], 'demo');
      expect(requests[1].body?['alias'], 'demo');
      expect(requests[2].body, {'id': 7, 'operate': 'stop'});
      expect(requests[3].body?['id'], 7);
      expect(requests[4].body, isNull);
      expect(
        (requests[5].body?['domains'] as List).single['domain'],
        'b.example.com',
      );
      expect(requests[6].body, {'id': 11, 'ssl': true});
      expect(requests[7].body, {'id': 11});
      // 1Panel 请求不得混入宝塔的表单签名参数。
      expect(requests[0].body?.containsKey('request_token'), isFalse);
    });
  });

  group('Baota website repository contract', () {
    late HttpServer server;
    late BaotaClient client;
    late BaotaWebsiteRepository repo;
    late Future<void> listener;
    final calls = <Map<String, String>>[];
    final siteRows = <Map<String, dynamic>>[];

    var addSiteReturns404 = false;
    var addSiteCreatesNothing = false;
    var addSiteStatus = true;
    var deleteSiteIgnores = false;
    var ftpCreateSucceeds = true;

    const demoRow = <String, dynamic>{
      'id': 1,
      'name': 'demo.example.com',
      'status': '1',
      'path': '/www/wwwroot/demo.example.com',
      'php_version': '82',
      'project_type': 'PHP',
      'ssl': 0,
      'addtime': '2026-11-01 10:00:00',
      'edate': '0000-00-00 00:00:00',
      'ps': '演示站点',
    };

    const stoppedRow = <String, dynamic>{
      'id': 2,
      'name': 'stopped.example.com',
      'status': '0',
      'path': '/www/wwwroot/stopped.example.com',
      'php_version': '00',
      'ssl': 1,
      'addtime': '2026-10-01 10:00:00',
    };

    void resetRows() {
      siteRows
        ..clear()
        ..add(Map<String, dynamic>.from(demoRow))
        ..add(Map<String, dynamic>.from(stoppedRow));
    }

    Future<void> writeJson(HttpResponse response, dynamic data) async {
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode(data));
      await response.close();
    }

    setUp(() async {
      calls.clear();
      resetRows();
      addSiteReturns404 = false;
      addSiteCreatesNothing = false;
      addSiteStatus = true;
      deleteSiteIgnores = false;
      ftpCreateSucceeds = true;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      listener = () async {
        await for (final request in server) {
          final raw = await utf8.decoder.bind(request).join();
          final fields = {
            ...request.uri.queryParameters,
            ...Uri.splitQueryString(raw),
          };
          calls.add({...fields, '__route': request.uri.path});
          final action = fields['action'] ?? '';

          switch (request.uri.path) {
            case '/data':
              final search = fields['search'] ?? '';
              final rows = search.isEmpty
                  ? siteRows
                  : siteRows
                        .where((row) => row['name'] == search)
                        .toList(growable: false);
              await writeJson(request.response, {
                'data': rows,
                'page': '共 ${rows.length} 条',
              });
            case '/site':
              switch (action) {
                case 'GetSiteDomains':
                  await writeJson(request.response, {
                    'domains': [
                      {'name': fields['siteName'] ?? 'demo.example.com'},
                    ],
                  });
                case 'GetSSL':
                  await writeJson(request.response, {
                    'status': true,
                    'key': 'cert-key',
                    'oid': 3,
                    'type': '1',
                    'domain': [
                      {'name': fields['siteName'] ?? ''},
                    ],
                    'endtime': '1765000000',
                  });
                case 'get_sites_log_path':
                  await writeJson(request.response, {'path': '/www/wwwlogs'});
                case 'GetSiteLogs':
                  await writeJson(
                    request.response,
                    'access-line-1\naccess-line-2',
                  );
                case 'get_site_errlog':
                  await writeJson(
                    request.response,
                    'error-line-1\nerror-line-2',
                  );
                case 'GetIndex':
                  await writeJson(request.response, 'index.html,index.php');
                case 'GetPHPVersion':
                  await writeJson(request.response, [
                    {'version': '82', 'status': true},
                    {'version': '74', 'status': false},
                  ]);
                case 'AddSite':
                  if (addSiteReturns404) {
                    if (!addSiteCreatesNothing) {
                      final webname =
                          jsonDecode(fields['webname'] ?? '{}')
                              as Map<String, dynamic>;
                      siteRows.add({
                        'id': 9,
                        'name': webname['domain'],
                        'status': '1',
                        'path': fields['path'],
                        'php_version': fields['version'],
                        'addtime': '2026-12-01 10:00:00',
                      });
                    }
                    request.response.statusCode = 404;
                    request.response.write('not found');
                    await request.response.close();
                  } else {
                    if (!addSiteCreatesNothing) {
                      final webname =
                          jsonDecode(fields['webname'] ?? '{}')
                              as Map<String, dynamic>;
                      siteRows.add({
                        'id': 9,
                        'name': webname['domain'],
                        'status': '1',
                        'path': fields['path'],
                        'php_version': fields['version'],
                        'addtime': '2026-12-01 10:00:00',
                      });
                    }
                    await writeJson(request.response, {
                      'siteStatus': addSiteStatus,
                      'siteId': 9,
                      'ftpStatus': fields['ftp'] == 'true'
                          ? ftpCreateSucceeds
                          : false,
                      'databaseStatus': false,
                      if (!addSiteStatus) 'msg': '宝塔拒绝创建站点',
                    });
                  }
                case 'SiteStart':
                case 'SiteStop':
                case 'AddDomain':
                case 'DelDomain':
                case 'CloseSSLConf':
                  await writeJson(request.response, {'status': true});
                case 'DeleteSite':
                  if (!deleteSiteIgnores) {
                    final id = int.tryParse(fields['id'] ?? '');
                    siteRows.removeWhere((row) => row['id'] == id);
                  }
                  await writeJson(request.response, {'status': true});
                default:
                  request.response.statusCode = 400;
                  request.response.write('unknown action $action');
                  await request.response.close();
              }
            case '/system':
              if (action == 'GetConcifInfo') {
                await writeJson(request.response, {
                  'sites_path': '/www/wwwroot',
                });
              } else {
                await writeJson(request.response, {'status': true});
              }
            default:
              request.response.statusCode = 404;
              await request.response.close();
          }
        }
      }();
      client = BaotaClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        apiKey: 'test-key',
        userAgent: 'MonoDash-Test',
      );
      repo = BaotaWebsiteRepository(BaotaApi(client));
    });

    tearDown(() async {
      client.dispose();
      await server.close(force: true);
      await listener;
    });

    Map<String, String> lastCall(String action) =>
        calls.lastWhere((fields) => fields['action'] == action);

    test('lists sites through /data getData with panel fields', () async {
      final result = await repo.searchWebsites(
        const WebsiteSearchReq(page: 1, pageSize: 20),
      );
      expect(result.total, 2);
      expect(result.items.map((item) => item.status).toList(), [
        'Running',
        'Stopped',
      ]);
      expect(result.items.first.primaryDomain, 'demo.example.com');
      expect(result.items.first.type, 'deployment');
      expect(result.items.last.type, 'static');

      final listCall = lastCall('getData');
      expect(listCall['__route'], '/data');
      expect(listCall['table'], 'sites');
      expect(listCall['p'], '1');
      expect(listCall['limit'], '20');
      expect(listCall['type'], '-1');
      expect(listCall.containsKey('search'), isFalse);

      await repo.searchWebsites(
        const WebsiteSearchReq(page: 2, pageSize: 5, name: 'demo'),
      );
      final searchCall = lastCall('getData');
      expect(searchCall['search'], 'demo');
      expect(searchCall['p'], '2');
      expect(searchCall['limit'], '5');
    });

    test('loads detail from row, domains, SSL and log path', () async {
      final detail = await repo.getWebsite(1);
      expect(detail.website.primaryDomain, 'demo.example.com');
      expect(detail.domains.single.domain, 'demo.example.com');
      expect(detail.ssl, isNotNull);
      expect(detail.accessLogPath, '/www/wwwlogs/demo.example.com.log');
      expect(detail.errorLogPath, '/www/wwwlogs/demo.example.com.error.log');
      expect(lastCall('GetSiteDomains')['id'], '1');
      expect(lastCall('GetSSL')['siteName'], 'demo.example.com');
      expect(lastCall('get_sites_log_path')['siteName'], 'demo.example.com');
    });

    test('creates a static site with the required AddSite fields', () async {
      await repo.createWebsite(
        const WebsiteCreateReq(
          alias: 'static.example.com',
          type: 'static',
          port: 80,
          remark: '静态站点',
          domains: [
            WebsiteDomainReq(domain: 'static.example.com'),
            WebsiteDomainReq(domain: 'www.static.example.com'),
          ],
        ),
      );

      final add = lastCall('AddSite');
      expect(add['__route'], '/site');
      expect(add['path'], '/www/wwwroot/static.example.com');
      expect(add['type'], '');
      expect(add['version'], '00');
      expect(add['port'], '80');
      expect(add['ps'], '静态站点');
      expect(add['type_id'], '0');
      expect(add['ftp'], 'false');
      expect(add['sql'], 'false');
      expect(add['codeing'], 'utf8');
      final webname = jsonDecode(add['webname']!) as Map<String, dynamic>;
      expect(webname['domain'], 'static.example.com');
      expect(webname['domainlist'], ['www.static.example.com']);
      expect(webname['count'], 1);
      // 静态站点不需要读取 PHP 版本。
      expect(
        calls.any((fields) => fields['action'] == 'GetPHPVersion'),
        isFalse,
      );
    });

    test('creates a PHP site using the enabled PHP version', () async {
      await repo.createWebsite(
        const WebsiteCreateReq(
          alias: 'php.example.com',
          type: 'deployment',
          port: 80,
          domains: [WebsiteDomainReq(domain: 'php.example.com')],
        ),
      );

      expect(lastCall('GetPHPVersion')['__route'], '/site');
      final add = lastCall('AddSite');
      expect(add['type'], 'PHP');
      expect(add['version'], '82');
    });

    test('reports the AddSite failure response even if a row exists', () async {
      addSiteStatus = false;

      await expectLater(
        repo.createWebsite(
          const WebsiteCreateReq(
            alias: 'rejected.example.com',
            type: 'static',
            domains: [WebsiteDomainReq(domain: 'rejected.example.com')],
          ),
        ),
        throwsA(
          isA<ApiBusinessException>().having(
            (error) => error.message,
            'message',
            '宝塔拒绝创建站点',
          ),
        ),
      );
      // 失败响应后不再做“按域名当成新建”的创建确认；只允许创建前的基线查询。
      final addIndex = calls.indexWhere((call) => call['action'] == 'AddSite');
      expect(addIndex, greaterThanOrEqualTo(0));
      expect(
        calls.skip(addIndex + 1).any((call) => call['action'] == 'getData'),
        isFalse,
      );
    });

    test('a 404 on AddSite only succeeds when the site appears', () async {
      addSiteReturns404 = true;
      await repo.createWebsite(
        const WebsiteCreateReq(
          alias: 'retry.example.com',
          type: 'static',
          port: 80,
          domains: [WebsiteDomainReq(domain: 'retry.example.com')],
        ),
      );
      expect(lastCall('getData')['search'], 'retry.example.com');

      addSiteCreatesNothing = true;
      await expectLater(
        repo.createWebsite(
          const WebsiteCreateReq(
            alias: 'missing.example.com',
            type: 'static',
            port: 80,
            domains: [WebsiteDomainReq(domain: 'missing.example.com')],
          ),
        ),
        throwsA(
          isA<ApiBusinessException>().having(
            (e) => e.message,
            'message',
            contains('未能在站点列表中找到'),
          ),
        ),
      );
    });

    test('maps FTP creation and verifies the site after success', () async {
      await repo.createWebsite(
        const WebsiteCreateReq(
          alias: 'ftp.example.com',
          type: 'static',
          port: 80,
          enableFtp: true,
          domains: [WebsiteDomainReq(domain: 'ftp.example.com')],
        ),
      );

      final add = lastCall('AddSite');
      expect(add['ftp'], 'true');
      // 宝塔 AddSite 只接受 ftp/sql 布尔开关，不接收自定义账号密码。
      expect(add.containsKey('ftp_user'), isFalse);
      expect(add.containsKey('ftp_password'), isFalse);
      expect(add['sql'], 'false');
      expect(lastCall('getData')['search'], 'ftp.example.com');
    });

    test('reports FTP failure without hiding the created site', () async {
      ftpCreateSucceeds = false;

      await expectLater(
        repo.createWebsite(
          const WebsiteCreateReq(
            alias: 'aux.example.com',
            type: 'static',
            port: 80,
            enableFtp: true,
            domains: [WebsiteDomainReq(domain: 'aux.example.com')],
          ),
        ),
        throwsA(
          isA<ApiBusinessException>()
              .having(
                (e) => e.errorCode,
                'errorCode',
                'SITE_CREATED_AUX_FAILED',
              )
              .having((e) => e.message, 'message', contains('FTP')),
        ),
      );
      expect(lastCall('AddSite')['ftp'], 'true');
      expect(lastCall('getData')['search'], 'aux.example.com');
    });

    test('does not report success when the new site is missing', () async {
      addSiteCreatesNothing = true;

      await expectLater(
        repo.createWebsite(
          const WebsiteCreateReq(
            alias: 'ghost.example.com',
            type: 'static',
            port: 80,
            domains: [WebsiteDomainReq(domain: 'ghost.example.com')],
          ),
        ),
        throwsA(
          isA<ApiBusinessException>().having(
            (e) => e.message,
            'message',
            contains('未能在站点列表中找到'),
          ),
        ),
      );
    });

    test('rejects unsupported create payloads before any request', () async {
      Future<void> expectRejected(
        WebsiteCreateReq req,
        String capability,
      ) async {
        final before = calls.length;
        await expectLater(
          repo.createWebsite(req),
          throwsA(
            isA<PanelCapabilityException>().having(
              (e) => e.capability,
              'capability',
              capability,
            ),
          ),
        );
        expect(calls.length, before, reason: 'no request may be sent');
      }

      await expectRejected(
        const WebsiteCreateReq(
          alias: 'ssl.example.com',
          type: 'static',
          enableSSL: true,
          websiteSSLID: 3,
          domains: [WebsiteDomainReq(domain: 'ssl.example.com')],
        ),
        'websiteSsl',
      );
      await expectRejected(
        const WebsiteCreateReq(
          alias: 'db.example.com',
          type: 'static',
          createDb: true,
          dbName: 'demo',
          dbUser: 'demo',
          dbPassword: 'secret',
          domains: [WebsiteDomainReq(domain: 'db.example.com')],
        ),
        'databases',
      );
      await expectRejected(
        const WebsiteCreateReq(
          alias: 'custom-ftp.example.com',
          type: 'static',
          enableFtp: true,
          ftpUser: 'demo',
          ftpPassword: 'secret',
          domains: [WebsiteDomainReq(domain: 'custom-ftp.example.com')],
        ),
        'websiteAdvanced',
      );
      await expectRejected(
        const WebsiteCreateReq(
          alias: 'v6.example.com',
          type: 'static',
          ipv6: true,
          domains: [WebsiteDomainReq(domain: 'v6.example.com')],
        ),
        'websiteAdvanced',
      );
      await expectRejected(
        const WebsiteCreateReq(
          alias: 'proxy.example.com',
          type: 'proxy',
          domains: [WebsiteDomainReq(domain: 'proxy.example.com')],
        ),
        'websiteAdvanced',
      );
      await expectRejected(
        const WebsiteCreateReq(
          alias: 'runtime.example.com',
          type: 'runtime',
          runtimeID: 5,
          domains: [WebsiteDomainReq(domain: 'runtime.example.com')],
        ),
        'phpRuntime',
      );
    });

    test('a 404 does not count a pre-existing site as created', () async {
      siteRows.add({
        'id': 5,
        'name': 'existing.example.com',
        'status': '1',
        'path': '/www/wwwroot/existing.example.com',
        'php_version': '00',
      });
      addSiteReturns404 = true;
      addSiteCreatesNothing = true;

      await expectLater(
        repo.createWebsite(
          const WebsiteCreateReq(
            alias: 'existing.example.com',
            type: 'static',
            domains: [WebsiteDomainReq(domain: 'existing.example.com')],
          ),
        ),
        throwsA(
          isA<ApiBusinessException>().having(
            (error) => error.message,
            'message',
            contains('已被站点 #5'),
          ),
        ),
      );
    });

    test('a 404 still succeeds when a different site id appears', () async {
      siteRows.add({
        'id': 5,
        'name': 'existing.example.com',
        'status': '1',
        'path': '/www/wwwroot/existing.example.com',
        'php_version': '00',
      });
      addSiteReturns404 = true;

      await repo.createWebsite(
        const WebsiteCreateReq(
          alias: 'existing.example.com',
          type: 'static',
          domains: [WebsiteDomainReq(domain: 'existing.example.com')],
        ),
      );

      expect(lastCall('getData')['search'], 'existing.example.com');
    });

    test('starts and stops a site with its panel name', () async {
      await repo.operateWebsite(1, 'stop');
      final stop = lastCall('SiteStop');
      expect(stop['id'], '1');
      expect(stop['name'], 'demo.example.com');

      await repo.operateWebsite(1, 'start');
      final start = lastCall('SiteStart');
      expect(start['id'], '1');
      expect(start['name'], 'demo.example.com');

      await expectLater(
        repo.operateWebsite(1, 'reload'),
        throwsA(isA<PanelCapabilityException>()),
      );
    });

    test('deletes a site and verifies it is gone', () async {
      await repo.deleteWebsite(2);
      final delete = lastCall('DeleteSite');
      expect(delete['id'], '2');
      expect(delete['webname'], 'stopped.example.com');
      expect(
        calls.where((fields) => fields['action'] == 'getData'),
        isNotEmpty,
      );
    });

    test('reports a delete that the panel did not apply', () async {
      deleteSiteIgnores = true;
      await expectLater(
        repo.deleteWebsite(2),
        throwsA(
          isA<ApiBusinessException>().having(
            (e) => e.message,
            'message',
            contains('未删除'),
          ),
        ),
      );
    });

    test('adds and deletes domains and closes HTTPS', () async {
      final domains = await repo.listDomains(1);
      final domain = domains.single;
      expect(domain.id, BaotaWebsiteMapper.domainKey('demo.example.com'));

      await repo.addDomains(1, const [
        WebsiteDomainReq(domain: 'extra.example.com'),
      ]);
      final add = lastCall('AddDomain');
      expect(add['id'], '1');
      expect(add['webname'], 'demo.example.com');
      expect(add['domain'], 'extra.example.com');

      await repo.deleteDomain(domain.id);
      final del = lastCall('DelDomain');
      expect(del['id'], '1');
      expect(del['webname'], 'demo.example.com');
      expect(del['domain'], 'demo.example.com');

      await repo.updateWebsiteHttps(1, {'enable': false});
      final close = lastCall('CloseSSLConf');
      expect(close['siteName'], 'demo.example.com');
      expect(close['updateOf'], '1');

      await expectLater(
        repo.updateWebsiteHttps(1, {'enable': true}),
        throwsA(isA<PanelCapabilityException>()),
      );
      expect(
        () => repo.updateDomainSsl(domain.id, true),
        throwsA(isA<PanelCapabilityException>()),
      );
    });

    test('reads access and error logs from their own endpoints', () async {
      final access = await repo.readWebsiteLog(1, WebsiteLogType.access);
      expect(access.lines, ['access-line-1', 'access-line-2']);
      expect(access.path, '/www/wwwlogs/demo.example.com.log');
      expect(lastCall('GetSiteLogs')['siteName'], 'demo.example.com');
      expect(lastCall('GetSiteLogs').containsKey('logType'), isFalse);

      final error = await repo.readWebsiteLog(1, WebsiteLogType.error);
      expect(error.lines, ['error-line-1', 'error-line-2']);
      expect(error.path, '/www/wwwlogs/demo.example.com.error.log');
      expect(lastCall('get_site_errlog')['siteName'], 'demo.example.com');
    });

    test('reads create metadata from the panel site root', () async {
      final metadata = await repo.getCreateMetadata();
      expect(metadata.websiteRootDir, '/www/wwwroot');
      expect(metadata.sitesRootDirOverride, '/www/wwwroot');
      expect(metadata.groups, isEmpty);
      expect(lastCall('GetConcifInfo')['__route'], '/system');
    });

    test('1Panel-only operations raise capability errors', () async {
      expect(
        () => repo.getWebsiteConfig(1),
        throwsA(
          isA<PanelCapabilityException>().having(
            (e) => e.capability,
            'capability',
            'websiteConfig',
          ),
        ),
      );
      expect(
        () => repo.getRewriteContent(1, 'rewrite'),
        throwsA(isA<PanelCapabilityException>()),
      );
      expect(
        () => repo.listWebsiteProxies(1),
        throwsA(isA<PanelCapabilityException>()),
      );
    });
  });
}
