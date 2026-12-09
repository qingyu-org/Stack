import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/presentation/features/baota/models/baota_env_service.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_providers.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_env_detail_page.dart';

void main() {
  testWidgets('service detail shows status, config and log entries', (
    tester,
  ) async {
    final config = <String, dynamic>{
      'web': {'type': 'nginx', 'version': '1.24', 'status': true},
    };
    final service = BaotaEnvService.parseAll(config).first;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          baotaEnvironmentProvider.overrideWith((ref, id) async => config),
        ],
        child: PerformanceModeScope(
          enabled: true,
          child: CupertinoApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BaotaEnvDetailPage(serverId: 1, service: service),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nginx 1.24'), findsOneWidget);
    expect(find.text('Configuration file'), findsOneWidget);
    expect(find.text('/www/server/nginx/conf/nginx.conf'), findsOneWidget);
    expect(find.text('Error log'), findsOneWidget);
    expect(find.text('/www/wwwlogs/nginx_error.log'), findsOneWidget);
    expect(find.text('Reload config'), findsOneWidget);
    expect(find.text('Running'), findsWidgets);
  });

  testWidgets('service detail fits a 320pt screen at 1.3x text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final config = <String, dynamic>{
      'web': {'type': 'nginx', 'version': '1.24', 'status': true},
    };
    final service = BaotaEnvService.parseAll(config).first;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          baotaEnvironmentProvider.overrideWith((ref, id) async => config),
        ],
        child: PerformanceModeScope(
          enabled: true,
          child: CupertinoApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: BaotaEnvDetailPage(serverId: 1, service: service),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Reload config'), findsOneWidget);
  });
}
