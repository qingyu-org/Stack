import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/presentation/features/baota/widgets/baota_waf_row_card.dart';

void main() {
  testWidgets('WAF row card renders title, details and state', (tester) async {
    await tester.pumpWidget(
      PerformanceModeScope(
        enabled: true,
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CupertinoPageScaffold(
            child: BaotaWafRowCard(
              row: {'name': '1.1.1.1', 'ps': 'office', 'open': true},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1.1.1.1'), findsOneWidget);
    expect(find.text('ON'), findsOneWidget);
  });
}
