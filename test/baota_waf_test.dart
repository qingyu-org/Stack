import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/dto/baota/baota_waf_dtos.dart';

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
}
