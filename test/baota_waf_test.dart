import 'dart:convert';
import 'dart:io';

import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/core/network/network_exceptions.dart';
import 'package:featherstack/data/api/baota/baota_waf_api.dart';
import 'package:featherstack/data/api/baota_api.dart';
import 'package:featherstack/data/dto/baota/baota_waf_dtos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BaotaWafOverview', () {
    test('parses config, totals and recent blocks', () {
      final overview = BaotaWafOverview.fromJson(
        config: const {'open': true, 'log': 1},
        total: const {
          'total': 3,
          'rules': [
            {'name': 'SQL 注入拦截', 'key': 'sql', 'value': 2},
            {'name': 'XSS 拦截', 'key': 'xss', 'value': 0},
            {'name': '扫描拦截', 'key': 'scan', 'value': 1},
          ],
        },
        logs: const {
          'status': true,
          'msg': {
            'data': [
              {
                'time_localtime': '2026-11-27 14:14:32',
                'ip': '34.14.117.108',
                'ip_country': '比利时',
                'type': 'GET',
                'uri': '/sites/default/settings.local.php',
                'filter_rule': '目录保护',
                'blockade': 'scan',
              },
            ],
          },
        },
      );

      expect(overview.enabled, isTrue);
      expect(overview.logEnabled, isTrue);
      expect(overview.totalBlocks, 3);
      expect(overview.rules, hasLength(3));
      expect(overview.activeRules.map((r) => r.key), ['sql', 'scan']);
      expect(overview.logs, hasLength(1));
      expect(overview.logs.single.ip, '34.14.117.108');
      expect(overview.logs.single.rule, '目录保护');
    });

    test('reads records from the model route top-level payload', () {
      final overview = BaotaWafOverview.fromJson(
        config: const {'open': true},
        total: const {},
        logs: const {
          'total': 1,
          'data': [
            {'ip': '203.0.113.9', 'uri': '/wp-login.php'},
          ],
        },
      );

      expect(overview.logs, hasLength(1));
      expect(overview.logs.single.ip, '203.0.113.9');
    });

    test('tolerates missing fields', () {
      final overview = BaotaWafOverview.fromJson(
        config: const {},
        total: const {},
        logs: const {'status': false},
      );
      expect(overview.enabled, isFalse);
      expect(overview.totalBlocks, 0);
      expect(overview.rules, isEmpty);
      expect(overview.logs, isEmpty);
    });
  });

  group('BaotaWafLogPage', () {
    test('parses paginated attack records and total from page html', () {
      final page = BaotaWafLogPage.fromJson(
        {
          'status': true,
          'msg': {
            'page': "<span class='Pcount'>共 27 条</span>",
            'data': [
              {
                'time_localtime': '2026-12-04 12:39:02',
                'server_name': 'demo.example.com',
                'ip': '66.132.186.203',
                'ip_country': '美国',
                'type': 'GET',
                'uri': '/.env',
                'filter_rule': '恶意扫描',
                'user_agent': 'CensysInspect',
                'incoming_value': '/.env',
                'blockade': 'scan',
              },
            ],
          },
        },
        page: 1,
        limit: 20,
      );

      expect(page.total, 27);
      expect(page.reportedTotal, 27);
      expect(page.hasMore, isTrue);
      expect(page.logs.single.serverName, 'demo.example.com');
      expect(page.logs.single.userAgent, 'CensysInspect');
      expect(page.logs.single.blockade, 'scan');
    });

    test('reads total when page html uses Pcurrent/Pcount tags', () {
      // 面板真实的 page 片段带 `Pcount` 标签名和冒号页码；只取标签后的
      // “共 N 条”，不能把 `Pcount` 里的冒号页码（本处为 3）当成总数，
      // 否则会把“暂无拦截记录”误判成有数据。
      final page = BaotaWafLogPage.fromJson(
        {
          'page':
              "<div><span class='Pcurrent'>1</span>"
              "<span class='Pcount'>共 0 条</span></div>",
          'total': 0,
          'data': <Object?>[],
        },
        page: 1,
        limit: 20,
      );

      expect(page.total, 0);
      expect(page.reportedTotal, 0);
      expect(page.hasMore, isFalse);

      final tagged = BaotaWafLogPage.fromJson(
        {
          'page':
              "<div><span class='Pcurrent'>1</span>"
              "<span class='Pcount'>共 12 条</span></div>",
        },
        page: 1,
        limit: 20,
      );
      expect(tagged.reportedTotal, 12);
    });

    test('uses rows when total is absent', () {
      final page = BaotaWafLogPage.fromJson(
        {
          'data': [
            for (var i = 0; i < 20; i++) {'uri': '/$i'},
          ],
        },
        page: 1,
        limit: 20,
      );

      expect(page.total, 20);
      expect(page.reportedTotal, isNull);
      expect(page.hasMore, isTrue);
    });
  });

  group('BaotaWafConfig', () {
    test('reads global switches and rule status codes', () {
      final config = BaotaWafConfig.fromJson(const {
        'open': true,
        'log': 1,
        'cc': {'open': true, 'status': 444, 'ps': 'CC 防御'},
        'scan': {'open': true, 'status': 444, 'ps': '扫描器'},
        'scan_conf': {'open': true, 'cycle': 60, 'limit': 120},
        'get': {'open': false, 'status': 403, 'ps': 'GET 防护'},
      });

      expect(config.enabled, isTrue);
      expect(config.logEnabled, isTrue);
      expect(config.rules.map((rule) => rule.key), ['scan', 'cc', 'get']);
      expect(config.rules.first.statusCode, 444);
      expect(config.rules.last.enabled, isFalse);
    });
  });

  group('BaotaWafApi log fallback', () {
    late HttpServer server;
    late BaotaClient client;
    late int routeStatus;
    late int sqlStatus;
    late String sqlMessage;

    setUp(() async {
      routeStatus = 400;
      sqlStatus = 400;
      sqlMessage = 'SQL table missing';
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        await utf8.decoder.bind(request).join();
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/btwaf/attack_report_log.json') {
          request.response.statusCode = routeStatus;
          request.response.write(jsonEncode({'status': false, 'msg': 'route'}));
        } else if (request.uri.path == '/plugin') {
          request.response.statusCode = sqlStatus;
          request.response.write(
            jsonEncode({'status': false, 'msg': sqlMessage}),
          );
        } else {
          request.response.write(jsonEncode({'status': true}));
        }
        await request.response.close();
      });
      client = BaotaClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        apiKey: 'waf-test-key',
        userAgent: 'FeatherStack-Test',
      );
    });

    tearDown(() async {
      client.dispose();
      await server.close(force: true);
    });

    test('keeps non-route client errors instead of hiding them', () async {
      routeStatus = 422;

      await expectLater(
        BaotaWafApi(BaotaApi(client)).getLogs(),
        throwsA(isA<HttpException>()),
      );
    });

    test(
      'falls back to an empty page when the legacy route is missing',
      () async {
        final page = await BaotaWafApi(BaotaApi(client)).getLogs();

        expect(page.total, 0);
        expect(page.logs, isEmpty);
      },
    );

    test('keeps server errors from the SQL fallback', () async {
      routeStatus = 400;
      sqlStatus = 500;

      await expectLater(
        BaotaWafApi(BaotaApi(client)).getLogs(),
        throwsA(isA<ServerException>()),
      );
    });

    test(
      'keeps generic SQL faults instead of calling them an empty log',
      () async {
        routeStatus = 400;
        sqlStatus = 200;
        sqlMessage = 'SQLSTATE[HY000]: General error: disk I/O error';

        await expectLater(
          BaotaWafApi(BaotaApi(client)).getLogs(),
          throwsA(isA<ApiBusinessException>()),
        );
      },
    );
  });
}
