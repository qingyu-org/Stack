import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mono_dash/core/localization/generated/app_localizations.dart';
import 'package:mono_dash/data/dto/baota/baota_file_dtos.dart';
import 'package:mono_dash/presentation/features/baota/providers/baota_providers.dart';
import 'package:mono_dash/presentation/features/baota/tabs/baota_files_tab.dart';

void main() {
  testWidgets('file browser renders directories and files', (tester) async {
    const key = (serverId: 1, path: '/www/wwwroot');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          baotaFilesProvider(key).overrideWith(
            (ref) async => const BaotaFileList(
              path: '/www/wwwroot',
              directories: [
                BaotaFileEntry(
                  name: 'site-a',
                  path: '/www/wwwroot/site-a',
                  isDirectory: true,
                  size: 4096,
                  modifiedAt: null,
                ),
              ],
              files: [
                BaotaFileEntry(
                  name: 'index.html',
                  path: '/www/wwwroot/index.html',
                  isDirectory: false,
                  size: 128,
                  modifiedAt: null,
                ),
              ],
            ),
          ),
        ],
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const CupertinoPageScaffold(
            child: BaotaFilesTab(serverId: 1),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('site-a'), findsOneWidget);
    expect(find.text('index.html'), findsOneWidget);
    expect(find.text('www'), findsOneWidget);
  });
}
