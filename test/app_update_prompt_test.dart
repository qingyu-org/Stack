import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:toastification/toastification.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/storage/storage_service.dart';
import 'package:featherstack/data/services/app_update_service.dart';
import 'package:featherstack/presentation/features/settings/providers/app_update_provider.dart';
import 'package:featherstack/presentation/features/settings/widgets/app_update_prompt.dart';

class _FakeStorageService extends StorageService {
  final Map<String, String> values = {};

  @override
  String? getString(String key) => values[key];

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

class _FakeUpdateService extends AppUpdateService {
  _FakeUpdateService(this.update);

  final AppUpdateInfo? update;
  int calls = 0;

  @override
  Future<AppUpdateInfo?> checkForUpdate({
    required String currentVersion,
    bool includePrereleases = true,
  }) async {
    calls++;
    return update;
  }
}

class _DeferredUpdateService extends AppUpdateService {
  _DeferredUpdateService(this.completer);

  final Completer<AppUpdateInfo?> completer;

  @override
  Future<AppUpdateInfo?> checkForUpdate({
    required String currentVersion,
    bool includePrereleases = true,
  }) => completer.future;
}

class _FailingUpdateService extends AppUpdateService {
  @override
  Future<AppUpdateInfo?> checkForUpdate({
    required String currentVersion,
    bool includePrereleases = true,
  }) async {
    throw const AppUpdateException('offline');
  }
}

const _update = AppUpdateInfo(
  version: AppVersion(major: 1, minor: 3, patch: 0, prerelease: ['beta', '11']),
  tag: 'v1.3.0-beta.11',
  title: 'FeatherStack v1.3.0-beta.11',
  notes: 'Release notes',
  releaseUrl: 'https://github.com/qingyu-org/Stack/releases/tag/v1.3.0-beta.11',
  prerelease: true,
  draft: false,
);

Widget _host(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: overrides,
    child: ToastificationWrapper(
      child: CupertinoApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}

Widget _checkButton({bool manual = true}) {
  return Consumer(
    builder: (context, ref, _) => CupertinoPageScaffold(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              onPressed: () => runAppUpdateCheck(context, ref, manual: manual),
              child: const Text('check'),
            ),
            if (ref.watch(appUpdateCheckingProvider) > 0)
              const Text('checking'),
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'FeatherStack',
      packageName: 'org.qingyu.stack',
      version: '1.3.0-beta.10',
      buildNumber: '42',
      buildSignature: '',
    );
  });

  testWidgets('manual check shows the update dialog and records the version', (
    tester,
  ) async {
    final storage = _FakeStorageService();
    await tester.pumpWidget(
      _host(_checkButton(), [
        storageServiceProvider.overrideWithValue(storage),
        appUpdateServiceProvider.overrideWithValue(_FakeUpdateService(_update)),
      ]),
    );

    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('1.3.0-beta.11'), findsOneWidget);
    expect(find.text('FeatherStack v1.3.0-beta.11'), findsOneWidget);
    expect(find.text('Pre-release'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsNothing);
    expect(storage.values['app_update_notified_version'], '1.3.0-beta.11');
    expect(storage.values['app_update_last_check_at'], isNotNull);
  });

  testWidgets('automatic check skips a version already notified', (
    tester,
  ) async {
    final service = _FakeUpdateService(_update);
    final storage = _FakeStorageService()
      ..values['app_update_notified_version'] = '1.3.0-beta.11';
    await tester.pumpWidget(
      _host(_checkButton(manual: false), [
        storageServiceProvider.overrideWithValue(storage),
        appUpdateServiceProvider.overrideWithValue(service),
      ]),
    );

    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsNothing);
    expect(service.calls, 1);
  });

  testWidgets('automatic check is throttled for 24 hours', (tester) async {
    final service = _FakeUpdateService(_update);
    final storage = _FakeStorageService()
      ..values['app_update_last_check_at'] = DateTime.now()
          .toUtc()
          .toIso8601String();
    await tester.pumpWidget(
      _host(_checkButton(manual: false), [
        storageServiceProvider.overrideWithValue(storage),
        appUpdateServiceProvider.overrideWithValue(service),
      ]),
    );

    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsNothing);
    expect(service.calls, 0);
  });

  testWidgets('manual check reports when already up to date', (tester) async {
    await tester.pumpWidget(
      _host(_checkButton(), [
        storageServiceProvider.overrideWithValue(_FakeStorageService()),
        appUpdateServiceProvider.overrideWithValue(_FakeUpdateService(null)),
      ]),
    );

    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();

    expect(find.text('You\'re up to date'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('manual check exposes loading state while request is pending', (
    tester,
  ) async {
    final completer = Completer<AppUpdateInfo?>();
    final storage = _FakeStorageService();
    await tester.pumpWidget(
      _host(_checkButton(), [
        storageServiceProvider.overrideWithValue(storage),
        appUpdateServiceProvider.overrideWithValue(
          _DeferredUpdateService(completer),
        ),
      ]),
    );

    await tester.tap(find.text('check'));
    await tester.pump();
    expect(find.text('checking'), findsOneWidget);

    completer.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('checking'), findsNothing);
    expect(find.text('You\'re up to date'), findsOneWidget);
    expect(storage.values['app_update_last_check_at'], isNotNull);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('manual check reports failures with the error detail', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(_checkButton(), [
        storageServiceProvider.overrideWithValue(_FakeStorageService()),
        appUpdateServiceProvider.overrideWithValue(_FailingUpdateService()),
      ]),
    );

    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();

    expect(find.text('Failed to check for updates'), findsOneWidget);
    expect(find.text('offline'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
