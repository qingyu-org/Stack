import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/data/dto/baota/baota_waf_dtos.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_providers.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_waf_page.dart';

Widget _host(BaotaWafOverview overview, List<BaotaWafTrendPoint> trend) {
  return ProviderScope(
    overrides: [
      baotaWafProvider.overrideWith((ref, serverId) async => overview),
      baotaWafTrendProvider.overrideWith((ref, serverId) async => trend),
    ],
    child: PerformanceModeScope(
      enabled: true,
      child: CupertinoApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const BaotaWafPage(serverId: 1),
      ),
    ),
  );
}

void main() {
  testWidgets('WAF dashboard renders metrics, trend and distribution', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const overview = BaotaWafOverview(
      enabled: true,
      logEnabled: true,
      totalBlocks: 128,
      todayRequests: 1000,
      maliciousRequests: 128,
      isolatedTrojan: 3,
      qps: 42.5,
      rules: [
        BaotaWafRuleStat(name: 'SQL injection', key: 'sql', value: 80),
        BaotaWafRuleStat(name: 'XSS', key: 'xss', value: 48),
      ],
      logs: [
        BaotaWafLog(
          time: '2026-12-04 10:00:00',
          ip: '1.1.1.1',
          location: 'US',
          method: 'GET',
          uri: '/index.php',
          rule: 'SQL injection',
          blockade: 'blocked',
        ),
        BaotaWafLog(
          time: '2026-12-04 10:01:00',
          ip: '1.1.1.1',
          location: 'US',
          method: 'GET',
          uri: '/login',
          rule: 'XSS',
          blockade: 'blocked',
        ),
      ],
    );
    final now = DateTime(2026, 12, 4);
    final trend = [
      for (var i = 0; i < 7; i++)
        BaotaWafTrendPoint(
          date: now.subtract(Duration(days: 6 - i)),
          count: i * 10,
        ),
    ];

    await tester.pumpWidget(_host(overview, trend));
    await tester.pumpAndSettle();

    expect(find.text('Nginx Firewall'), findsWidgets);
    expect(find.text('1000'), findsOneWidget);
    expect(find.text('128'), findsWidgets);
    expect(find.text('43'), findsOneWidget);
    expect(find.text('Blocks in the last 7 days'), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.byType(PieChart), findsOneWidget);
    expect(find.text('1.1.1.1'), findsOneWidget);
    expect(find.text('/index.php'), findsOneWidget);
  });
}
