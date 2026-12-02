import 'package:flutter_test/flutter_test.dart';
import 'package:mono_dash/data/dto/baota/baota_waf_dtos.dart';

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
}
