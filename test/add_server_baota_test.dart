import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/domain/entities/panel_node.dart';
import 'package:featherstack/domain/entities/panel_probe_result.dart';
import 'package:featherstack/domain/entities/panel_type.dart';
import 'package:featherstack/domain/entities/server.dart';
import 'package:featherstack/presentation/features/servers/providers/servers_provider.dart';
import 'package:featherstack/presentation/features/servers/widgets/add_server_sheet.dart';
import 'package:toastification/toastification.dart';

class _RecordingServersNotifier extends ServersNotifier {
  int? probePort;
  PanelType? probePanelType;
  int? savedPort;
  PanelType? savedPanelType;

  @override
  FutureOr<List<Server>> build() => const [];

  @override
  Future<PanelProbeResult> testConnection({
    required String host,
    required int port,
    required String apiKey,
    bool isHttps = false,
    PanelType panelType = PanelType.onePanel,
    bool allowInsecureConnections = false,
    CancelToken? cancelToken,
  }) async {
    probePort = port;
    probePanelType = panelType;
    return PanelProbeResult(isPro: false, nodes: [PanelNode.local()]);
  }

  @override
  Future<void> addServer({
    required String name,
    required String host,
    required int port,
    required String apiKey,
    PanelType panelType = PanelType.onePanel,
    bool isHttps = false,
    bool allowInsecureConnections = false,
    PanelProbeResult? probe,
  }) async {
    savedPort = port;
    savedPanelType = panelType;
  }
}

Widget _app(PanelType type, {List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: overrides,
    child: ToastificationWrapper(
      child: PerformanceModeScope(
        enabled: true,
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AddServerSheet(initialPanelType: type),
        ),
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

Future<void> _submit(WidgetTester tester, {required String port}) async {
  final fields = find.byType(CupertinoTextField);
  await tester.enterText(fields.at(1), '127.0.0.1');
  await tester.enterText(fields.at(2), port);
  await tester.enterText(fields.at(3), 'api-key');
  await tester.tap(find.text('Create'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 5));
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
    expect(find.textContaining('allowlist'), findsOneWidget);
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

  testWidgets('an empty Baota port probes and saves port 8888', (tester) async {
    _useTallScreen(tester);
    final notifier = _RecordingServersNotifier();
    await tester.pumpWidget(
      _app(
        PanelType.baota,
        overrides: [serversNotifierProvider.overrideWith(() => notifier)],
      ),
    );
    await tester.pump();

    await _submit(tester, port: '');

    expect(notifier.probePort, 8888);
    expect(notifier.probePanelType, PanelType.baota);
    expect(notifier.savedPort, 8888);
    expect(notifier.savedPanelType, PanelType.baota);
  });

  testWidgets('an empty 1Panel port probes and saves port 10000', (
    tester,
  ) async {
    _useTallScreen(tester);
    final notifier = _RecordingServersNotifier();
    await tester.pumpWidget(
      _app(
        PanelType.onePanel,
        overrides: [serversNotifierProvider.overrideWith(() => notifier)],
      ),
    );
    await tester.pump();

    await _submit(tester, port: '');

    expect(notifier.probePort, 10000);
    expect(notifier.probePanelType, PanelType.onePanel);
    expect(notifier.savedPort, 10000);
  });

  testWidgets('an explicit Baota port is kept for probe and save', (
    tester,
  ) async {
    _useTallScreen(tester);
    final notifier = _RecordingServersNotifier();
    await tester.pumpWidget(
      _app(
        PanelType.baota,
        overrides: [serversNotifierProvider.overrideWith(() => notifier)],
      ),
    );
    await tester.pump();

    await _submit(tester, port: '9443');

    expect(notifier.probePort, 9443);
    expect(notifier.savedPort, 9443);
  });

  testWidgets('an out-of-range port is rejected before probing', (
    tester,
  ) async {
    _useTallScreen(tester);
    final notifier = _RecordingServersNotifier();
    await tester.pumpWidget(
      _app(
        PanelType.baota,
        overrides: [serversNotifierProvider.overrideWith(() => notifier)],
      ),
    );
    await tester.pump();

    await _submit(tester, port: '70000');

    expect(notifier.probePort, isNull);
    expect(notifier.savedPort, isNull);
    expect(find.text('Create'), findsOneWidget);
  });

  testWidgets('a port embedded in the address wins over the field', (
    tester,
  ) async {
    _useTallScreen(tester);
    final notifier = _RecordingServersNotifier();
    await tester.pumpWidget(
      _app(
        PanelType.baota,
        overrides: [serversNotifierProvider.overrideWith(() => notifier)],
      ),
    );
    await tester.pump();

    final fields = find.byType(CupertinoTextField);
    await tester.enterText(fields.at(1), 'https://example.com:9443');
    await tester.pump();
    // The host handler fills the field with 9443; override it to prove the
    // address-embedded port still wins.
    await tester.enterText(fields.at(2), '9999');
    await tester.enterText(fields.at(3), 'api-key');
    await tester.tap(find.text('Create'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 5));

    expect(notifier.probePort, 9443);
    expect(notifier.savedPort, 9443);
  });

  testWidgets('port 65535 is accepted as the upper boundary', (tester) async {
    _useTallScreen(tester);
    final notifier = _RecordingServersNotifier();
    await tester.pumpWidget(
      _app(
        PanelType.baota,
        overrides: [serversNotifierProvider.overrideWith(() => notifier)],
      ),
    );
    await tester.pump();

    await _submit(tester, port: '65535');

    expect(notifier.probePort, 65535);
    expect(notifier.savedPort, 65535);
  });

  testWidgets('port 0 is rejected before probing', (tester) async {
    _useTallScreen(tester);
    final notifier = _RecordingServersNotifier();
    await tester.pumpWidget(
      _app(
        PanelType.baota,
        overrides: [serversNotifierProvider.overrideWith(() => notifier)],
      ),
    );
    await tester.pump();

    await _submit(tester, port: '0');

    expect(notifier.probePort, isNull);
    expect(notifier.savedPort, isNull);
    expect(find.text('Create'), findsOneWidget);
  });
}
