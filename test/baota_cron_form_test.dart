import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/presentation/features/baota/widgets/baota_cron_form_sheet.dart';

void main() {
  testWidgets('cron form selects type first and swaps fields', (tester) async {
    await tester.pumpWidget(
      CupertinoApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CupertinoPageScaffold(
          child: BaotaCronFormSheet(onSubmit: (draft) async {}),
        ),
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
  });
}
