import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mono_dash/core/localization/generated/app_localizations.dart';
import 'package:mono_dash/core/performance/performance_mode.dart';
import 'package:mono_dash/data/dto/baota/baota_dto.dart';
import 'package:mono_dash/presentation/features/baota/providers/baota_providers.dart';
import 'package:mono_dash/presentation/features/baota/tabs/baota_overview_tab.dart';
import 'package:mono_dash/presentation/features/baota/tabs/baota_sites_tab.dart';

Widget _app(Widget child, {List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: overrides,
    child: PerformanceModeScope(
      enabled: true,
      child: CupertinoApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}

void main() {
  testWidgets('Baota overview shows real metrics and unknown values', (
    tester,
  ) async {
    const overview = BaotaOverview(
      system: 'CentOS 8',
      hostname: 'prod-1',
      cpuUsagePercent: 12.5,
      cpuCores: 4,
      memoryTotalMb: 4096,
      memoryUsedMb: 1024,
      uptime: '3 days',
      load1: 0.1,
      load5: 0.2,
      load15: 0.3,
      disks: [BaotaDisk(path: '/', totalGb: 100, usedGb: 40, usedPercent: 40)],
    );

    await tester.pumpWidget(
      _app(
        const BaotaOverviewTab(serverId: 1),
        overrides: [
          baotaOverviewProvider(1).overrideWith((ref) async => overview),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('prod-1'), findsOneWidget);
    expect(find.text('CentOS 8'), findsOneWidget);
    expect(find.text('12.5%'), findsOneWidget);
    expect(find.text('1.00 GB / 4.00 GB'), findsOneWidget);
    expect(find.text('Disk · /'), findsOneWidget);
    expect(find.textContaining('40.0%'), findsOneWidget);
  });

  testWidgets('missing Baota fields render as unknown instead of zero', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BaotaOverviewTab(serverId: 2),
        overrides: [
          baotaOverviewProvider(
            2,
          ).overrideWith((ref) async => const BaotaOverview(system: 'Debian')),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('0%'), findsNothing);
    expect(find.text('0 B'), findsNothing);
  });

  testWidgets('Baota overview failure offers an understandable retry', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BaotaOverviewTab(serverId: 3),
        overrides: [
          baotaOverviewProvider(
            3,
          ).overrideWith((ref) async => throw StateError('panel unreachable')),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Failed to load Baota data'), findsOneWidget);
    expect(find.textContaining('panel unreachable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('unsupported Baota feature is labelled as unsupported', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BaotaOverviewTab(serverId: 4),
        overrides: [
          baotaOverviewProvider(
            4,
          ).overrideWith((ref) async => throw StateError('当前面板版本不支持该功能')),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('This panel version does not expose this feature'),
      findsOneWidget,
    );
  });

  testWidgets('Baota sites empty state has a refresh action', (tester) async {
    await tester.pumpWidget(
      _app(
        const BaotaSitesTab(serverId: 5),
        overrides: [
          baotaSitesProvider(5).overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('No sites found'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);
  });
}
