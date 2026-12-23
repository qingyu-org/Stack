import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_providers.dart';
import 'package:featherstack/presentation/features/baota/widgets/baota_cron_form_sheet.dart';

Widget _host({
  required Widget child,
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    overrides: overrides,
    child: CupertinoApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CupertinoPageScaffold(child: child),
    ),
  );
}

void main() {
  testWidgets('cron form selects type first and swaps fields', (tester) async {
    await tester.pumpWidget(
      _host(
        overrides: [
          baotaSitesProvider(1).overrideWith((ref) async => const []),
        ],
        child: BaotaCronFormSheet(serverId: 1, onSubmit: (draft) async {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shell script'), findsOneWidget);
    expect(find.text('Request URL'), findsOneWidget);
    expect(find.text('Back up site'), findsOneWidget);
    expect(find.text('Back up database'), findsOneWidget);
    expect(find.text('Command'), findsOneWidget);

    await tester.tap(find.text('Back up site'));
    await tester.pumpAndSettle();

    expect(find.text('Site'), findsOneWidget);
    expect(find.text('Keep copies'), findsOneWidget);
    expect(find.text('Command'), findsNothing);
    expect(find.text('All sites'), findsOneWidget);
  });

  testWidgets('editing a daily task shows its saved hour and minute', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        child: BaotaCronFormSheet(
          serverId: 1,
          job: const BaotaCronJob(
            id: '2',
            name: 'renew',
            type: 'day',
            whereHour: '7',
            whereMinute: '9',
            shellType: 'toShell',
            command: 'echo renew',
          ),
          onSubmit: (draft) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Runs every day at 07:09'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CupertinoTextField && widget.controller?.text == '7',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CupertinoTextField && widget.controller?.text == '9',
      ),
      findsOneWidget,
    );
  });

  testWidgets('backup site target is a multi-select dropdown', (tester) async {
    await tester.pumpWidget(
      _host(
        overrides: [
          baotaSitesProvider(1).overrideWith(
            (ref) async => const [
              BaotaSite(id: '1', name: 'xrbk.cn', remark: 'main'),
              BaotaSite(id: '2', name: 'example.com'),
            ],
          ),
        ],
        child: BaotaCronFormSheet(
          serverId: 1,
          job: const BaotaCronJob(
            id: '3',
            name: 'backup',
            type: 'day',
            whereHour: '2',
            whereMinute: '30',
            shellType: 'site',
            target: 'xrbk.cn',
            save: 5,
          ),
          onSubmit: (draft) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Runs every day at 02:30'), findsOneWidget);
    expect(find.text('xrbk.cn'), findsOneWidget);
    expect(find.text('All sites'), findsNothing);

    await tester.tap(find.text('xrbk.cn'));
    await tester.pumpAndSettle();

    expect(find.text('All sites'), findsOneWidget);
    expect(find.text('example.com'), findsOneWidget);
    expect(find.text('main'), findsOneWidget);
  });
}
