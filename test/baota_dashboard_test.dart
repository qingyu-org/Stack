import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/domain/entities/server.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_providers.dart';
import 'package:featherstack/presentation/features/baota/tabs/baota_overview_tab.dart';
import 'package:featherstack/presentation/features/baota/tabs/baota_sites_tab.dart';
import 'package:featherstack/presentation/features/dashboard/models/dashboard_view_state.dart';
import 'package:featherstack/presentation/features/dashboard/providers/dashboard_provider.dart';
import 'package:featherstack/presentation/features/dashboard/screens/dashboard_page.dart';
import 'package:featherstack/presentation/features/servers/providers/servers_provider.dart';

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
  testWidgets('Baota overview reuses the shared dashboard with charts', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BaotaOverviewTab(serverId: 1),
        overrides: [
          serversNotifierProvider.overrideWith(_EmptyServersNotifier.new),
          dashboardControllerProvider.overrideWith(
            () => _FakeDashboardController(
              AsyncValue.data(DashboardViewState.dummy()),
            ),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.byType(DashboardPage), findsOneWidget);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('Memory'), findsOneWidget);
    expect(tester.takeException(), isNull);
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

class _EmptyServersNotifier extends ServersNotifier {
  @override
  Future<List<Server>> build() async => const [];
}

class _FakeDashboardController extends DashboardController {
  _FakeDashboardController(this._value);

  final AsyncValue<DashboardViewState> _value;

  @override
  Future<DashboardViewState> build() {
    return _value.when(
      data: (value) async => value,
      error: (error, stack) => Future<DashboardViewState>.error(error, stack),
      loading: () => Completer<DashboardViewState>().future,
    );
  }

  @override
  Future<void> refreshCurrent() async {}
}
