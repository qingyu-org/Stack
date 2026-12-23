import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/data/dto/baota/baota_plugin_dto.dart';
import 'package:featherstack/presentation/features/baota/plugins/baota_plugin_specs.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_plugin_provider.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_plugin_center_page.dart';

BaotaPluginSpec _spec(String id) =>
    baotaPluginSpecs.firstWhere((spec) => spec.id == id);

const _waf = BaotaPluginInfo(
  name: 'btwaf',
  title: 'Nginx 防火墙',
  description: 'WAF',
  installed: true,
  installedVersion: '9.6',
  availableVersion: '9.6',
  availableMinVersion: '9.6',
  canInstall: false,
);

const _syssafe = BaotaPluginInfo(
  name: 'syssafe',
  title: '系统加固',
  description: 'Hardening',
  installed: false,
  installedVersion: '',
  availableVersion: '2.1',
  availableMinVersion: '2.1',
  canInstall: true,
);

const _fail2ban = BaotaPluginInfo(
  name: 'fail2ban',
  title: 'Fail2ban Manager',
  description: 'Brute-force protection',
  installed: true,
  installedVersion: '1.9',
  availableVersion: '1.9',
  availableMinVersion: '1.9',
  canInstall: false,
);

Widget _host(BaotaPluginCatalog catalog) {
  return ProviderScope(
    overrides: [
      baotaPluginCatalogProvider.overrideWith((ref, serverId) async => catalog),
    ],
    child: PerformanceModeScope(
      enabled: true,
      child: CupertinoApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const BaotaPluginCenterPage(serverId: 1),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'plugin center shows installed, installable and unavailable states',
    (tester) async {
      // 插件中心是懒加载 SliverList；放大视口确保最后一张卡片也会构建。
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.reset);
      final catalog = BaotaPluginCatalog([
        BaotaPluginCatalogEntry(spec: _spec('btwaf'), info: _waf),
        BaotaPluginCatalogEntry(spec: _spec('syssafe'), info: _syssafe),
        BaotaPluginCatalogEntry(spec: _spec('monitor')),
        BaotaPluginCatalogEntry(
          spec: _spec('tamper_proof'),
          error: StateError('network'),
        ),
        BaotaPluginCatalogEntry(spec: _spec('fail2ban'), info: _fail2ban),
      ]);

      await tester.pumpWidget(_host(catalog));
      await tester.pumpAndSettle();

      expect(find.text('Plugin center'), findsWidgets);
      expect(find.text('2 / 5'), findsOneWidget);
      expect(find.text('Nginx Firewall'), findsOneWidget);
      expect(find.text('Fail2ban'), findsOneWidget);
      expect(find.text('Open'), findsNWidgets(2));
      expect(find.text('Uninstall'), findsNWidgets(2));
      expect(find.text('System hardening'), findsOneWidget);
      expect(find.text('Not installed'), findsOneWidget);
      expect(find.text('Not available on this panel'), findsOneWidget);
      expect(find.textContaining('Status check failed'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    },
  );
}
