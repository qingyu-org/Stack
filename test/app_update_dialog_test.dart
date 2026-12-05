import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/data/services/app_update_service.dart';
import 'package:featherstack/presentation/features/settings/widgets/app_update_prompt.dart';

const _currentVersion = '1.3.0-beta.10';

Widget _host() {
  return CupertinoApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => CupertinoPageScaffold(
        child: Center(
          child: CupertinoButton(
            onPressed: () => showAppUpdateDialog(
              context,
              update: AppUpdateInfo(
                version: AppVersion.tryParse('1.3.0-beta.11')!,
                tag: 'v1.3.0-beta.11',
                title: 'FeatherStack v1.3.0-beta.11',
                notes: 'Fixed panel login and Baota HTTPS.',
                releaseUrl:
                    'https://github.com/qingyu-org/Stack/releases/tag/v1.3.0-beta.11',
                prerelease: true,
                draft: false,
                publishedAt: DateTime.utc(2026, 12, 4),
              ),
              currentVersion: _currentVersion,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('update dialog shows versions, notes and pre-release badge', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('1.3.0-beta.11'), findsOneWidget);
    expect(find.text('FeatherStack v1.3.0-beta.11'), findsOneWidget);
    expect(find.text('1.3.0-beta.10'), findsOneWidget);
    expect(find.text('Pre-release'), findsOneWidget);
    expect(find.text('What\'s new'), findsOneWidget);
    expect(find.text('Fixed panel login and Baota HTTPS.'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
  });
}
