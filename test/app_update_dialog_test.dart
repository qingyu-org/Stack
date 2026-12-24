import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/data/services/app_update_downloader.dart';
import 'package:featherstack/data/services/app_update_platform.dart';
import 'package:featherstack/data/services/app_update_service.dart';
import 'package:featherstack/presentation/features/settings/providers/app_update_provider.dart';
import 'package:featherstack/presentation/features/settings/widgets/app_update_prompt.dart';

const _currentVersion = '1.3.0-beta.10';

const _update = AppUpdateInfo(
  version: AppVersion(major: 1, minor: 3, patch: 0, prerelease: ['beta', '11']),
  tag: 'v1.3.0-beta.11',
  title: 'FeatherStack v1.3.0-beta.11',
  notes: 'Fixed panel login and Baota HTTPS.',
  releaseUrl: 'https://github.com/qingyu-org/Stack/releases/tag/v1.3.0-beta.11',
  prerelease: true,
  draft: false,
  assets: [
    AppUpdateAsset(
      name: 'FeatherStack-v1.3.0-beta.11-arm64-v8a.apk',
      downloadUrl: 'https://example.com/stack-arm64.apk',
      size: 8,
    ),
    AppUpdateAsset(
      name: 'FeatherStack-v1.3.0-beta.11-universal.apk',
      downloadUrl: 'https://example.com/stack-universal.apk',
      size: 16,
    ),
  ],
);

class _FakeUpdatePlatform implements AppUpdatePlatform {
  _FakeUpdatePlatform({
    this.supportsInAppUpdate = true,
    this.abi = 'arm64-v8a',
    List<AppUpdateInstallOutcome> outcomes = const [],
  }) : _outcomes = [...outcomes];

  @override
  final bool supportsInAppUpdate;
  final String? abi;
  final List<AppUpdateInstallOutcome> _outcomes;

  int installCalls = 0;
  int settingsCalls = 0;
  String? lastPath;

  @override
  Future<String?> currentAbi() async => abi;

  @override
  Future<AppUpdateInstallOutcome> installApk(String path) async {
    installCalls++;
    lastPath = path;
    if (_outcomes.isNotEmpty) return _outcomes.removeAt(0);
    return AppUpdateInstallOutcome.started;
  }

  @override
  Future<void> openInstallSettings() async {
    settingsCalls++;
  }
}

class _FakeUpdateDownloader implements AppUpdateDownloader {
  _FakeUpdateDownloader({this.gate, this.error});

  final Completer<void>? gate;
  Object? error;
  AppUpdateAsset? lastAsset;
  String? lastPath;

  @override
  Future<String> prepareDownloadPath(AppUpdateAsset asset) async {
    return '/tmp/updates/${asset.name}';
  }

  @override
  Future<AppUpdateDownloadResult> download({
    required AppUpdateAsset asset,
    required String savePath,
    AppUpdateProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    lastAsset = asset;
    lastPath = savePath;
    onProgress?.call(4, 8);
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    onProgress?.call(8, 8);
    return AppUpdateDownloadResult(path: savePath, bytes: 8);
  }
}

Widget _host({
  required AppUpdatePlatform platform,
  AppUpdateDownloader? downloader,
}) {
  return ProviderScope(
    overrides: [
      appUpdatePlatformProvider.overrideWithValue(platform),
      if (downloader != null)
        appUpdateDownloaderProvider.overrideWithValue(downloader),
    ],
    child: CupertinoApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => CupertinoPageScaffold(
          child: Center(
            child: CupertinoButton(
              onPressed: () => showAppUpdateDialog(
                context,
                update: _update,
                currentVersion: _currentVersion,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('update sheet shows versions, notes and pre-release badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(platform: _FakeUpdatePlatform(supportsInAppUpdate: false)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('1.3.0-beta.11'), findsOneWidget);
    expect(find.text('FeatherStack v1.3.0-beta.11'), findsOneWidget);
    expect(find.text('1.3.0-beta.10'), findsOneWidget);
    expect(find.text('Pre-release'), findsOneWidget);
    expect(find.text('What\'s new'), findsOneWidget);
    expect(
      find.textContaining(
        'Fixed panel login and Baota HTTPS',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.text('Opens GitHub Releases in your browser'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('in-app update downloads with progress and opens installer', (
    tester,
  ) async {
    final gate = Completer<void>();
    final platform = _FakeUpdatePlatform();
    final downloader = _FakeUpdateDownloader(gate: gate);

    await tester.pumpWidget(_host(platform: platform, downloader: downloader));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Update now'), findsOneWidget);
    expect(find.textContaining('Package 8 B'), findsOneWidget);

    await tester.tap(find.text('Update now'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Downloading update'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('4 B / 8 B'), findsOneWidget);
    expect(downloader.lastAsset?.name, endsWith('-arm64-v8a.apk'));
    expect(downloader.lastPath, endsWith('-arm64-v8a.apk'));

    gate.complete();
    await tester.pumpAndSettle();

    expect(platform.installCalls, 1);
    expect(platform.lastPath, downloader.lastPath);
    expect(find.text('Downloading update'), findsNothing);
  });

  testWidgets('install permission is requested and resumed automatically', (
    tester,
  ) async {
    final platform = _FakeUpdatePlatform(
      outcomes: [
        AppUpdateInstallOutcome.permissionRequired,
        AppUpdateInstallOutcome.started,
      ],
    );
    final downloader = _FakeUpdateDownloader();

    await tester.pumpWidget(_host(platform: platform, downloader: downloader));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();

    expect(find.text('Install permission required'), findsOneWidget);
    expect(platform.installCalls, 1);

    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(platform.settingsCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(platform.installCalls, 2);
    expect(find.text('Install permission required'), findsNothing);
  });

  testWidgets('download failure stays in the sheet and can be retried', (
    tester,
  ) async {
    final platform = _FakeUpdatePlatform();
    final downloader = _FakeUpdateDownloader(
      error: const AppUpdateDownloadException('offline'),
    );

    await tester.pumpWidget(_host(platform: platform, downloader: downloader));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();

    expect(find.text('Failed to download the update'), findsOneWidget);
    expect(find.text('offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    downloader.error = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(platform.installCalls, 1);
    expect(find.text('Failed to download the update'), findsNothing);
  });

  testWidgets('unsupported ABI falls back to the universal package', (
    tester,
  ) async {
    final platform = _FakeUpdatePlatform(abi: 'x86_64');

    await tester.pumpWidget(
      _host(platform: platform, downloader: _FakeUpdateDownloader()),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // x86_64 没有单独包，但存在 universal 包，仍走应用内更新。
    expect(find.text('Update now'), findsOneWidget);
  });

  testWidgets('missing matching APK falls back to the release page', (
    tester,
  ) async {
    const aabOnly = AppUpdateInfo(
      version: AppVersion(
        major: 1,
        minor: 3,
        patch: 0,
        prerelease: ['beta', '11'],
      ),
      tag: 'v1.3.0-beta.11',
      title: 'FeatherStack v1.3.0-beta.11',
      notes: '',
      releaseUrl:
          'https://github.com/qingyu-org/Stack/releases/tag/v1.3.0-beta.11',
      prerelease: true,
      draft: false,
      assets: [
        AppUpdateAsset(
          name: 'FeatherStack-v1.3.0-beta.11.aab',
          downloadUrl: 'https://example.com/app.aab',
          size: 32,
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appUpdatePlatformProvider.overrideWithValue(_FakeUpdatePlatform()),
        ],
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAppUpdateDialog(
                    context,
                    update: aabOnly,
                    currentVersion: _currentVersion,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Download'), findsOneWidget);
    expect(
      find.text(
        'No package matches this device. Opening the release page instead.',
      ),
      findsOneWidget,
    );
  });
}
