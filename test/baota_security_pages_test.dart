import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';
import 'package:featherstack/data/dto/baota/baota_overview_dto.dart';
import 'package:featherstack/data/dto/baota/baota_security_dtos.dart';
import 'package:featherstack/data/dto/baota/baota_site_advanced_dtos.dart';
import 'package:featherstack/data/dto/baota/baota_site_settings_dto.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_providers.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_environment_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_firewall_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_monitor_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_mysql_users_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_recycle_bin_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_site_settings_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_ssh_page.dart';

Widget _host(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: overrides,
    child: PerformanceModeScope(
      enabled: true,
      child: CupertinoApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}

void main() {
  testWidgets('firewall page shows switches and allowed ports', (tester) async {
    const snapshot = BaotaFirewallSnapshot(
      status: BaotaFirewallStatus(
        sshPort: 2222,
        sshEnabled: true,
        pingEnabled: false,
        firewallEnabled: true,
      ),
      rules: [
        BaotaFirewallRule(id: '1', port: '80', remark: 'HTTP', addTime: ''),
        BaotaFirewallRule(id: '2', port: '443', remark: 'HTTPS', addTime: ''),
      ],
    );
    await tester.pumpWidget(
      _host(const BaotaFirewallPage(serverId: 1), [
        baotaFirewallProvider.overrideWith((ref, id) async => snapshot),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('System firewall'), findsWidgets);
    expect(find.text('SSH port'), findsOneWidget);
    expect(find.text('2222'), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(find.text('HTTPS'), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsNWidgets(3));
  });

  testWidgets('SSH page shows login methods and scan result', (tester) async {
    const config = BaotaSshConfig(
      passwordLogin: false,
      pubkeyLogin: true,
      rsaAuth: true,
      rootLoginType: 'no',
      rootLoginTypes: {'yes': 'Allowed', 'no': 'Disabled'},
    );
    const items = [
      BaotaSshScanItem(
        name: 'SSH port',
        harm: 'Default port',
        repaired: false,
        suggestion: 'Change the port',
      ),
    ];
    await tester.pumpWidget(
      _host(const BaotaSshPage(serverId: 1), [
        baotaSshConfigProvider.overrideWith((ref, id) async => config),
        baotaSshScanProvider.overrideWith((ref, id) async => items),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Password login'), findsOneWidget);
    expect(find.text('Public key login'), findsOneWidget);
    expect(find.text('Root login'), findsOneWidget);
    expect(find.text('Disabled'), findsOneWidget);
    expect(find.text('SSH port'), findsOneWidget);
    expect(find.text('Risk found'), findsOneWidget);
  });

  testWidgets('mysql users page expands every granted host', (tester) async {
    const users = [
      BaotaMysqlUser(
        name: 'app_user',
        hosts: [
          BaotaMysqlHost(host: '%', hasPassword: true),
          BaotaMysqlHost(host: 'localhost'),
        ],
      ),
    ];
    await tester.pumpWidget(
      _host(const BaotaMysqlUsersPage(serverId: 1), [
        baotaMysqlUsersProvider.overrideWith((ref, id) async => users),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('app_user'), findsNWidgets(2));
    expect(find.text('Host: %'), findsOneWidget);
    expect(find.text('Host: localhost'), findsOneWidget);
    expect(find.text('New MySQL user'), findsWidgets);
  });

  testWidgets('environment page lists installed services', (tester) async {
    final config = <String, dynamic>{
      'web': {'type': 'nginx', 'version': '1.24', 'status': true},
      'php': [
        {'version': '8.2', 'status': true},
      ],
      'mysql': {'setup': true, 'version': '8.0', 'status': false},
    };
    await tester.pumpWidget(
      _host(const BaotaEnvironmentPage(serverId: 1), [
        baotaEnvironmentProvider.overrideWith((ref, id) async => config),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('NGINX · 1.24'), findsOneWidget);
    expect(find.text('PHP · 8.2'), findsOneWidget);
    expect(find.text('MySQL · 8.0'), findsOneWidget);
    expect(find.text('Running'), findsNWidgets(2));
    expect(find.text('Stopped'), findsOneWidget);
  });

  testWidgets('site settings page shows php, docs, limits and password', (
    tester,
  ) async {
    const settings = BaotaSiteSettings(
      phpVersion: '82',
      phpVersions: [
        BaotaPhpVersion(version: '00', name: 'Static', installed: true),
        BaotaPhpVersion(version: '82', name: 'PHP-82', installed: true),
      ],
      indexFiles: ['index.html', 'index.php'],
      runPath: '/public',
      runDirs: ['/', '/public'],
      perServerLimit: 100,
      perIpLimit: 10,
      rateKb: 512,
      passwordEnabled: true,
    );
    await tester.pumpWidget(
      _host(
        const BaotaSiteSettingsPage(
          serverId: 1,
          websiteId: 7,
          siteName: 'example.com',
        ),
        [
          baotaSiteSettingsProvider.overrideWith((ref, key) async => settings),
          baotaSiteRedirectsProvider.overrideWith(
            (ref, key) async => const [
              BaotaRedirectRule(
                siteName: 'example.com',
                name: 'old',
                targetUrl: 'https://new.example.com',
                path: '/old',
                permanent: true,
              ),
            ],
          ),
          baotaSiteProxiesProvider.overrideWith(
            (ref, key) async => const [
              BaotaProxyRule(
                siteName: 'example.com',
                name: 'api',
                path: '/api',
                targetUrl: 'http://127.0.0.1:7001',
              ),
            ],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PHP version'), findsOneWidget);
    expect(find.text('PHP 8.2'), findsOneWidget);
    expect(find.text('Default documents'), findsOneWidget);
    expect(find.text('index.html'), findsOneWidget);
    expect(find.text('Run directory'), findsOneWidget);
    expect(find.text('/public'), findsWidgets);
    expect(find.text('Traffic limits'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('Password access'), findsOneWidget);
    expect(find.text('Enabled'), findsOneWidget);
    expect(find.text('old'), findsOneWidget);
    expect(find.text('301'), findsOneWidget);
    expect(find.text('api'), findsOneWidget);
  });

  testWidgets('site settings page marks sections that failed to load', (
    tester,
  ) async {
    const settings = BaotaSiteSettings(
      phpVersion: '82',
      phpVersions: [
        BaotaPhpVersion(version: '82', name: 'PHP-82', installed: true),
      ],
      indexFiles: [],
      runPath: '/',
      runDirs: ['/'],
      perServerLimit: 0,
      perIpLimit: 0,
      rateKb: 0,
      passwordEnabled: false,
      indexLoaded: false,
      limitLoaded: false,
      passwordLoaded: false,
    );
    await tester.pumpWidget(
      _host(
        const BaotaSiteSettingsPage(
          serverId: 1,
          websiteId: 7,
          siteName: 'example.com',
        ),
        [
          baotaSiteSettingsProvider.overrideWith((ref, key) async => settings),
          baotaSiteRedirectsProvider.overrideWith((ref, key) async => const []),
          baotaSiteProxiesProvider.overrideWith((ref, key) async => const []),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Failed to load, tap to retry'), findsNWidgets(3));
    expect(find.text('Default documents'), findsOneWidget);
    expect(find.text('Password access'), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsNothing);
  });

  testWidgets('recycle bin page lists deleted items and state', (tester) async {
    const bin = BaotaRecycleBin(
      enabled: true,
      items: [
        BaotaRecycleItem(
          rname: '_bt_tmp_1',
          originalPath: '/www/a.txt',
          name: 'a.txt',
          isDirectory: false,
          size: 2048,
        ),
      ],
    );
    await tester.pumpWidget(
      _host(const BaotaRecycleBinPage(serverId: 1), [
        baotaRecycleBinProvider.overrideWith((ref, id) async => bin),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recycle bin is on'), findsOneWidget);
    expect(find.text('a.txt'), findsOneWidget);
    expect(find.text('/www/a.txt'), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsOneWidget);
  });

  testWidgets('monitor page renders live resource cards', (tester) async {
    const overview = BaotaOverview(
      cpuUsagePercent: 12.5,
      cpuCores: 4,
      memoryTotalMb: 2048,
      memoryUsedMb: 1024,
      load1: 0.5,
      load5: 0.4,
      load15: 0.3,
      networkUpKb: 10,
      networkDownKb: 20,
    );
    await tester.pumpWidget(
      _host(const BaotaMonitorPage(serverId: 1), [
        baotaOverviewProvider.overrideWith((ref, id) async => overview),
      ]),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('12.5%'), findsOneWidget);
    expect(find.text('4 cores'), findsOneWidget);
    expect(find.text('50.0%'), findsOneWidget);
    expect(find.text('0.50'), findsOneWidget);
    expect(find.text('Load'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
