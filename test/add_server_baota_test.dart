import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mono_dash/core/localization/generated/app_localizations.dart';
import 'package:mono_dash/core/performance/performance_mode.dart';
import 'package:mono_dash/domain/entities/panel_type.dart';
import 'package:mono_dash/presentation/features/servers/widgets/add_server_sheet.dart';

Widget _app(PanelType type) {
  return ProviderScope(
    child: PerformanceModeScope(
      enabled: true,
      child: CupertinoApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AddServerSheet(initialPanelType: type),
      ),
    ),
  );
}

List<String> _fieldTexts(WidgetTester tester) => tester
    .widgetList<CupertinoTextField>(find.byType(CupertinoTextField))
    .map((field) => field.controller?.text ?? '')
    .toList();

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('a new Baota panel defaults to port 8888 and its API hint', (
    tester,
  ) async {
    _useTallScreen(tester);
    await tester.pumpWidget(_app(PanelType.baota));
    await tester.pump();

    expect(_fieldTexts(tester), contains('8888'));
    expect(_fieldTexts(tester), isNot(contains('10000')));
    expect(find.textContaining('Panel API key'), findsOneWidget);
    expect(find.textContaining('IP allowlist'), findsOneWidget);
  });

  testWidgets('a new 1Panel stays on port 10000 with its own hint', (
    tester,
  ) async {
    _useTallScreen(tester);
    await tester.pumpWidget(_app(PanelType.onePanel));
    await tester.pump();

    expect(_fieldTexts(tester), contains('10000'));
    expect(_fieldTexts(tester), isNot(contains('8888')));
    expect(
      find.textContaining('Panel API key from Baota settings'),
      findsNothing,
    );
    expect(
      find.textContaining('in 1Panel under Panel Settings'),
      findsOneWidget,
    );
  });
}
