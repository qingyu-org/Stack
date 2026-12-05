import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toastification/toastification.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_ssl_provider.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_site_ssl_page.dart';

Widget _host(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: overrides,
    child: ToastificationWrapper(
      child: PerformanceModeScope(
        enabled: true,
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('deployed certificate shows status and HTTPS controls', (
    tester,
  ) async {
    const snapshot = BaotaSiteSslSnapshot(
      enabled: true,
      httpToHttps: true,
      type: '4',
      provider: '自定义证书',
      expireDate: '2026-12-31T00:00:00.000Z',
      domains: ['example.com', 'www.example.com'],
      tlsVersions: ['TLSv1.2', 'TLSv1.3'],
    );
    await tester.pumpWidget(
      _host(
        const BaotaSiteSslPage(
          serverId: 1,
          websiteId: 7,
          siteName: 'example.com',
        ),
        [baotaSiteSslProvider.overrideWith((ref, key) async => snapshot)],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HTTPS certificate'), findsWidgets);
    expect(find.text('HTTPS enabled'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    expect(find.text('example.com · www.example.com'), findsOneWidget);
    expect(find.text('TLSv1.2 · TLSv1.3'), findsOneWidget);
    expect(find.text('Force HTTPS'), findsOneWidget);
    expect(find.text('Disable SSL'), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsOneWidget);
    expect(find.text('Deploy and enable'), findsOneWidget);
  });

  testWidgets('site without a certificate only offers deployment', (
    tester,
  ) async {
    const snapshot = BaotaSiteSslSnapshot(
      enabled: false,
      httpToHttps: false,
      type: '',
      provider: '',
      expireDate: '',
      domains: ['example.com'],
      tlsVersions: [],
    );
    await tester.pumpWidget(
      _host(
        const BaotaSiteSslPage(
          serverId: 1,
          websiteId: 7,
          siteName: 'example.com',
        ),
        [baotaSiteSslProvider.overrideWith((ref, key) async => snapshot)],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No certificate deployed'), findsOneWidget);
    expect(find.text('Force HTTPS'), findsNothing);
    expect(find.text('Disable SSL'), findsNothing);
    expect(find.byType(CupertinoSwitch), findsNothing);
    expect(find.text('Certificate (PEM)'), findsOneWidget);
    expect(find.text('Private key (PEM)'), findsOneWidget);

    await tester.tap(find.text('Deploy and enable'));
    await tester.pumpAndSettle();
    expect(
      find.text('Paste both the certificate and the private key'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
