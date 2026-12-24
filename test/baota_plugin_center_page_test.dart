import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/data/dto/baota/baota_extra_dtos.dart';
import 'package:featherstack/data/dto/baota/baota_plugin_dto.dart';
import 'package:featherstack/presentation/features/baota/plugins/baota_plugin_specs.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_plugin_provider.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_providers.dart';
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

/// 新版网站监控的内部名是 `monitor`，旧版是 `total`。
const _monitorNew = BaotaPluginInfo(
  name: 'monitor',
  title: '网站监控报表',
  description: '新版监控报表',
  installed: true,
  installedVersion: '4',
  availableVersion: '4',
  availableMinVersion: '4.2',
  canInstall: false,
);

Widget _host(
  BaotaPluginCatalog catalog, {
  List<BaotaBackgroundTask> tasks = const [],
  Size size = const Size(800, 1400),
}) {
  return ProviderScope(
    overrides: [
      baotaPluginCatalogProvider.overrideWith((ref, serverId) async => catalog),
      baotaBackgroundTasksProvider.overrideWith((ref, serverId) async => tasks),
    ],
    child: PerformanceModeScope(
      enabled: true,
      // 列表用 MediaQuery 的尺寸决定渲染范围，单设 surfaceSize 不够，
      // 超出屏幕的卡片不会被搭出来。
      child: MediaQuery(
        data: MediaQueryData(size: size),
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const BaotaPluginCenterPage(serverId: 1),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'plugin center shows installed, installable and unavailable states',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final catalog = BaotaPluginCatalog([
        BaotaPluginCatalogEntry(spec: _spec('monitor'), info: _monitorNew),
        BaotaPluginCatalogEntry(spec: _spec('btwaf'), info: _waf),
        BaotaPluginCatalogEntry(spec: _spec('syssafe'), info: _syssafe),
        BaotaPluginCatalogEntry(
          spec: _spec('monitor'),
          error: StateError('network'),
        ),
        BaotaPluginCatalogEntry(spec: _spec('fail2ban'), info: _fail2ban),
      ]);

      await tester.pumpWidget(_host(catalog));
      await tester.pumpAndSettle();

      expect(find.text('Plugin center'), findsWidgets);
      // 顶部概览：已安装 3 / 共 5。
      expect(find.text('3'), findsWidgets);
      expect(
        tester
            .widget<Text>(
              find
                  .ancestor(
                    of: find.text('3 / 5', findRichText: true),
                    matching: find.byType(Text),
                  )
                  .first,
            )
            .textSpan!
            .toPlainText(),
        '3 / 5',
      );
      // 每张卡显示自己的名字，不再都叫“网站监控”。
      expect(find.text('Site monitor'), findsWidgets);
      expect(find.text('Nginx Firewall'), findsOneWidget);
      expect(find.text('System hardening'), findsOneWidget);
      expect(find.text('Fail2ban'), findsOneWidget);
      expect(
        find.textContaining('Blocked stats and recent attack log'),
        findsOneWidget,
      );
      expect(
        find.textContaining('SSH and login brute-force protection'),
        findsOneWidget,
      );
      expect(find.text('Open'), findsNWidgets(3));
      // 卸载收进卡片右侧的“…”菜单，卡片上只留一个最该点的动作。
      expect(find.byIcon(TablerIcons.dots), findsNWidgets(3));
      expect(find.text('Uninstall'), findsNothing);
      expect(
        find.textContaining('Critical directory and command protection'),
        findsOneWidget,
      );
      // 概览里的“安装 1”统计和卡片上的安装按钮。
      expect(find.text('Install'), findsNWidgets(2));
      expect(find.textContaining('Status check failed'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    },
  );

  testWidgets('site monitor card uses the plain plugin name', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final catalog = BaotaPluginCatalog([
      BaotaPluginCatalogEntry(spec: _spec('monitor'), info: _monitorNew),
    ]);

    await tester.pumpWidget(_host(catalog));
    await tester.pumpAndSettle();

    // 旧版报表已移除，新版就是“网站监控”，不再带“（新版）”后缀。
    expect(find.text('Site monitor'), findsOneWidget);
    expect(find.text('Site monitor (new)'), findsNothing);
    expect(find.text('Site monitor (legacy)'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('running install task shows its progress on the plugin card', (
    tester,
  ) async {
    final catalog = BaotaPluginCatalog([
      BaotaPluginCatalogEntry(spec: _spec('btwaf'), info: _waf),
      BaotaPluginCatalogEntry(spec: _spec('syssafe'), info: _syssafe),
    ]);

    await tester.pumpWidget(
      _host(
        catalog,
        tasks: const [
          BaotaBackgroundTask(
            id: 't-1',
            name: '安装[syssafe]',
            status: 'running',
            progress: 35,
            message: '正在下载安装包',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // 安装中：状态胶囊、进度、面板消息都来自后台任务，而不是目录里的 setup。
    expect(find.text('Installing'), findsNWidgets(2));
    // 圆圈只是无限动画，不能有自动化测试也停不下来的转圈。
    expect(find.byType(CupertinoActivityIndicator), findsNothing);
    expect(find.text('35%'), findsOneWidget);
    expect(find.text('正在下载安装包'), findsOneWidget);
    // 已安装的插件不受影响。
    expect(find.text('Nginx Firewall'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('install task without a progress value shows a waiting bar', (
    tester,
  ) async {
    final catalog = BaotaPluginCatalog([
      BaotaPluginCatalogEntry(spec: _spec('syssafe'), info: _syssafe),
    ]);

    await tester.pumpWidget(
      _host(
        catalog,
        tasks: const [
          BaotaBackgroundTask(
            id: 't-3',
            name: 'Install syssafe',
            status: 'running',
          ),
        ],
      ),
    );
    // pumpAndSettle would wait on the indeterminate spinner, so pump twice.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('Installing'), findsWidgets);
  });

  testWidgets('failed install task offers a retry', (tester) async {
    final catalog = BaotaPluginCatalog([
      BaotaPluginCatalogEntry(spec: _spec('syssafe'), info: _syssafe),
    ]);

    await tester.pumpWidget(
      _host(
        catalog,
        tasks: const [
          BaotaBackgroundTask(
            id: 't-2',
            name: '安装[syssafe]',
            status: 'error',
            progress: 20,
            message: '依赖缺少',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Installation failed'), findsOneWidget);
    expect(find.textContaining('Installation failed'), findsWidgets);
    expect(find.text('依赖缺少'), findsWidgets);
    expect(find.text('Retry install'), findsOneWidget);
  });
}
