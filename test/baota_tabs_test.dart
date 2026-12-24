import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/presentation/common/components/swipe_action_cell.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';
import 'package:featherstack/domain/repositories/baota_repository.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_providers.dart';
import 'package:featherstack/presentation/features/baota/tabs/baota_containers_tab.dart';
import 'package:featherstack/presentation/features/baota/tabs/baota_cron_tab.dart';
import 'package:featherstack/presentation/features/baota/tabs/baota_databases_tab.dart';
import 'package:featherstack/presentation/features/baota/tabs/baota_sites_tab.dart';
import 'package:toastification/toastification.dart';

class _TabRepository implements BaotaRepository {
  _TabRepository({
    this.sites = const [],
    this.cronJobs = const [],
    this.containers = const [],
    this.failSiteListTimes = 0,
    this.failOperations = false,
  });

  final List<BaotaSite> sites;
  final List<BaotaCronJob> cronJobs;
  final List<BaotaDockerContainer> containers;
  final int failSiteListTimes;
  final bool failOperations;

  int siteListCalls = 0;
  int siteCalls = 0;
  bool? lastSiteRunning;

  int cronCalls = 0;
  bool? lastCronEnabled;

  int dockerCalls = 0;
  String? lastDockerOperation;

  @override
  Future<List<BaotaSite>> listSites({String search = ''}) async {
    siteListCalls++;
    if (siteListCalls <= failSiteListTimes) {
      throw StateError('panel unreachable');
    }
    return sites;
  }

  @override
  Future<void> setSiteRunning(BaotaSite site, bool running) async {
    if (failOperations) throw StateError('operation rejected');
    siteCalls++;
    lastSiteRunning = running;
  }

  @override
  Future<void> deleteSite(BaotaSite site) async => setSiteRunning(site, false);

  @override
  Future<List<BaotaDatabase>> listDatabases() async => const [];

  @override
  Future<List<BaotaCronJob>> listCronJobs() async => cronJobs;

  @override
  Future<void> setCronEnabled(BaotaCronJob job, bool enabled) async {
    if (failOperations) throw StateError('operation rejected');
    cronCalls++;
    lastCronEnabled = enabled;
  }

  @override
  Future<List<BaotaDockerContainer>> listDockerContainers() async => containers;

  @override
  Future<void> operateDockerContainer(
    BaotaDockerContainer container,
    String operation,
  ) async {
    if (failOperations) throw StateError('operation rejected');
    dockerCalls++;
    lastDockerOperation = operation;
  }

  @override
  Future<void> deleteDockerContainer(BaotaDockerContainer container) async {}

  @override
  Future<BaotaOverview> getOverview({String fallbackHostname = ''}) async =>
      const BaotaOverview();

  @override
  Future<BaotaFileList> listFiles(String path) async =>
      BaotaFileList(path: path, directories: const [], files: const []);

  @override
  Future<BaotaFileBody> readFile(String path) async =>
      const BaotaFileBody(data: '', size: 0);

  @override
  Future<void> saveFile(String path, String content, {int? stMtime}) async {}

  @override
  Future<void> createDirectory(String path) async {}

  @override
  Future<void> deleteFile(String path, {required bool isDirectory}) async {}

  @override
  Future<void> renameFile(String source, String target) async {}

  @override
  Future<void> copyFile(String source, String target) async {}

  @override
  Future<void> compressFiles({
    required String dirPath,
    required List<String> names,
    required String archivePath,
  }) async {}

  @override
  Future<void> extractArchive({
    required String archivePath,
    required String targetDir,
  }) async {}

  @override
  Future<void> setFilePermissions({
    required String path,
    required String mode,
    required String owner,
  }) async {}

  @override
  Future<void> downloadFile(String remotePath, String savePath) async {}

  @override
  Future<void> uploadFile({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  }) async {}

  @override
  Future<BaotaWafOverview?> getWafOverview() async => null;

  @override
  Future<BaotaWafConfig> getWafConfig() async => const BaotaWafConfig(
    enabled: false,
    logEnabled: false,
    rules: [],
    raw: {},
  );

  @override
  Future<BaotaWafLogPage> listWafLogs({
    int page = 1,
    int limit = 20,
    String keyword = '',
    String startTime = '',
    String endTime = '',
  }) async =>
      const BaotaWafLogPage(logs: [], total: 0, page: 1, hasMore: false);

  @override
  Future<void> setWafEnabled(bool enabled) async {}

  @override
  Future<void> setWafLogEnabled(bool enabled) async {}

  @override
  Future<void> setWafRuleEnabled(String key, bool enabled) async {}

  @override
  Future<void> setWafRuleStatus(String key, int statusCode) async {}

  @override
  Future<BaotaDockerContainerConfig> getDockerContainerConfig(
    String id,
  ) async => BaotaDockerContainerConfig(id: id);

  @override
  Future<void> createDockerContainer(BaotaDockerContainerConfig config) async {}

  @override
  Future<void> updateDockerContainer(BaotaDockerContainerConfig config) async {}
}

Widget _host(Widget child, {List<Override> overrides = const []}) {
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

Override _repo(_TabRepository repo) =>
    baotaRepositoryProvider.overrideWith((ref, serverId) async => repo);

/// Lets an auto-closing toast finish so no timer outlives the test.
Future<void> _drainToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

/// Swipes a site card left to reveal the start/stop and delete actions.
Future<void> _openSiteActions(WidgetTester tester, String key) async {
  // 卡片会自己轮询状态，刷新后滑动条可能弹回；最多重试几次直到按钮出现。
  for (var attempt = 0; attempt < 3; attempt++) {
    await tester.drag(
      find.byKey(ValueKey('baota-site-swipe-' + key)),
      const Offset(-90, 0),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    if (find
        .byKey(ValueKey('baota-site-toggle-' + key))
        .evaluate()
        .isNotEmpty) {
      return;
    }
  }
}

void main() {
  testWidgets('database list empty state shows the create entry', (
    tester,
  ) async {
    final repo = _TabRepository();
    await tester.pumpWidget(
      _host(
        const BaotaDatabasesTab(serverId: 1),
        overrides: [
          _repo(repo),
          baotaDatabasesProvider(1).overrideWith((ref) async => const []),
          baotaDatabaseServiceProvider(1).overrideWith(
            (ref) async =>
                const BaotaMysqlServiceState(installed: true, running: true),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No databases found'), findsOneWidget);
    expect(find.text('New database'), findsOneWidget);
  });

  testWidgets('cron list empty state shows the create entry', (tester) async {
    await tester.pumpWidget(
      _host(
        const BaotaCronTab(serverId: 2),
        overrides: [
          _repo(_TabRepository()),
          baotaCronJobsProvider(2).overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('No cron jobs found'), findsOneWidget);
    expect(find.text('New scheduled task'), findsOneWidget);
  });

  testWidgets('docker list empty state is shown', (tester) async {
    await tester.pumpWidget(
      _host(
        const BaotaContainersTab(serverId: 3),
        overrides: [
          _repo(_TabRepository()),
          baotaDockerContainersProvider(
            3,
          ).overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('No Docker containers found'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);
  });

  testWidgets('retry after a failed site load refetches and shows data', (
    tester,
  ) async {
    final repo = _TabRepository(
      failSiteListTimes: 1,
      sites: const [BaotaSite(id: '1', name: 'example.com', status: '1')],
    );
    await tester.pumpWidget(
      _host(const BaotaSitesTab(serverId: 4), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Failed to load Baota data'), findsOneWidget);
    expect(repo.siteListCalls, 1);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.siteListCalls, 2);
    expect(find.text('example.com'), findsOneWidget);
    expect(find.text('Failed to load Baota data'), findsNothing);
  });

  testWidgets('stopping a running site calls the repository and reloads', (
    tester,
  ) async {
    final repo = _TabRepository(
      sites: const [BaotaSite(id: '1', name: 'example.com', status: '1')],
    );
    await tester.pumpWidget(
      _host(const BaotaSitesTab(serverId: 5), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();
    final listCallsBefore = repo.siteListCalls;

    await _openSiteActions(tester, '1');
    await tester.tap(find.byKey(const ValueKey('baota-site-toggle-1')));
    await tester.pumpAndSettle();

    expect(repo.siteCalls, 1);
    expect(repo.lastSiteRunning, isFalse);
    expect(repo.siteListCalls, greaterThan(listCallsBefore));
    expect(find.text('Site stopped'), findsOneWidget);
    await _drainToast(tester);
  });

  testWidgets('restarting a Baota container sends the restart operation', (
    tester,
  ) async {
    final repo = _TabRepository(
      containers: const [
        BaotaDockerContainer(
          id: 'c1',
          name: 'nginx',
          state: 'running',
          image: 'nginx:1.27',
        ),
      ],
    );
    await tester.pumpWidget(
      _host(const BaotaContainersTab(serverId: 6), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Restart'));
    await tester.pumpAndSettle();

    expect(repo.dockerCalls, 1);
    expect(repo.lastDockerOperation, 'restart');
    expect(find.text('Operation completed'), findsOneWidget);
    await _drainToast(tester);
  });

  testWidgets('disabling an enabled cron job calls the repository', (
    tester,
  ) async {
    final repo = _TabRepository(
      cronJobs: const [
        BaotaCronJob(id: '1', name: 'backup', status: '1', type: 'shell'),
      ],
    );
    await tester.pumpWidget(
      _host(const BaotaCronTab(serverId: 7), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(CupertinoSwitch));
    await tester.pumpAndSettle();

    expect(repo.cronCalls, 1);
    expect(repo.lastCronEnabled, isFalse);
    await _drainToast(tester);
  });

  testWidgets('an unknown site state is not turned into a start action', (
    tester,
  ) async {
    final repo = _TabRepository(
      sites: const [BaotaSite(id: '1', name: 'unknown.com')],
    );
    await tester.pumpWidget(
      _host(const BaotaSitesTab(serverId: 9), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('Start'), findsNothing);
    expect(find.text('Stop'), findsNothing);

    await _openSiteActions(tester, '1');
    expect(find.byKey(const ValueKey('baota-site-toggle-1')), findsNothing);
    expect(find.byKey(const ValueKey('baota-site-delete-1')), findsOneWidget);
    expect(repo.siteCalls, 0);
  });

  testWidgets('an unknown cron state cannot be toggled', (tester) async {
    final repo = _TabRepository(
      cronJobs: const [BaotaCronJob(id: '1', name: 'backup')],
    );
    await tester.pumpWidget(
      _host(const BaotaCronTab(serverId: 10), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unknown'), findsWidgets);
    expect(find.byKey(const ValueKey('baota-cron-switch-1')), findsNothing);

    expect(repo.cronCalls, 0);
  });

  testWidgets('an unknown container state disables start and stop', (
    tester,
  ) async {
    final repo = _TabRepository(
      containers: const [BaotaDockerContainer(id: 'c1', name: 'mystery')],
    );
    await tester.pumpWidget(
      _host(const BaotaContainersTab(serverId: 11), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('Start'), findsNothing);
    expect(find.text('Stop'), findsNothing);
    final toggle = tester.widget<CupertinoButton>(
      find.descendant(
        of: find.byKey(const ValueKey('baota-container-toggle')),
        matching: find.byType(CupertinoButton),
      ),
    );
    expect(toggle.onPressed, isNull);

    await tester.tap(
      find.byKey(const ValueKey('baota-container-toggle')),
      warnIfMissed: false,
    );
    await tester.pump();

    expect(repo.dockerCalls, 0);
    // Restart does not depend on the current running state and stays available.
    expect(find.text('Restart'), findsOneWidget);
  });

  testWidgets(
    'deleting a site asks for confirmation and calls the repository',
    (tester) async {
      final repo = _TabRepository(
        sites: const [BaotaSite(id: '1', name: 'old.example.com', status: '1')],
      );
      await tester.pumpWidget(
        _host(const BaotaSitesTab(serverId: 17), overrides: [_repo(repo)]),
      );
      await tester.pumpAndSettle();

      await _openSiteActions(tester, '1');
      await tester.tap(find.byKey(const ValueKey('baota-site-delete-1')));
      await tester.pumpAndSettle();

      expect(find.text('Delete website'), findsOneWidget);
      expect(find.textContaining('This cannot be undone'), findsOneWidget);

      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(repo.siteCalls, 1);
      expect(find.text('Website deleted'), findsOneWidget);
      await _drainToast(tester);
    },
  );

  testWidgets('a failed site operation surfaces an error and stays usable', (
    tester,
  ) async {
    final repo = _TabRepository(
      sites: const [BaotaSite(id: '1', name: 'example.com', status: '1')],
      failOperations: true,
    );
    await tester.pumpWidget(
      _host(const BaotaSitesTab(serverId: 8), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    await _openSiteActions(tester, '1');
    await tester.tap(find.byKey(const ValueKey('baota-site-toggle-1')));
    await tester.pumpAndSettle();

    expect(repo.siteCalls, 0);
    expect(find.text('Operation failed'), findsOneWidget);
    expect(find.textContaining('operation rejected'), findsOneWidget);
    // The toast sits above the list; let it leave before swiping again.
    await _drainToast(tester);
    await _openSiteActions(tester, '1');
    expect(find.byKey(const ValueKey('baota-site-toggle-1')), findsOneWidget);
  });

  testWidgets('a stopped site offers Start and sends running=true', (
    tester,
  ) async {
    final repo = _TabRepository(
      sites: const [BaotaSite(id: '1', name: 'idle.com', status: '0')],
    );
    await tester.pumpWidget(
      _host(const BaotaSitesTab(serverId: 12), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();
    final listCallsBefore = repo.siteListCalls;

    await _openSiteActions(tester, '1');
    // 站点在面板里是停止状态，只能给出“启动”动作，不会出现“停止”。
    final cell = tester.widget<SwipeActionCell>(
      find.byKey(const ValueKey('baota-site-swipe-1')),
    );
    final action = cell.actions.first;
    expect(action.label, 'Start');
    expect(action.icon, CupertinoIcons.play_fill);
    expect(find.text('Stop'), findsNothing);
    expect(find.byKey(const ValueKey('baota-site-toggle-1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('baota-site-toggle-1')));
    await tester.pumpAndSettle();

    expect(repo.siteCalls, 1);
    expect(repo.lastSiteRunning, isTrue);
    expect(repo.siteListCalls, greaterThan(listCallsBefore));
    expect(find.text('Site started'), findsOneWidget);
    await _drainToast(tester);
  });

  testWidgets('an unrecognized non-empty site status stays unknown', (
    tester,
  ) async {
    final repo = _TabRepository(
      sites: const [BaotaSite(id: '1', name: 'odd.com', status: 'mystery')],
    );
    await tester.pumpWidget(
      _host(const BaotaSitesTab(serverId: 13), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('Start'), findsNothing);
    expect(find.text('Stop'), findsNothing);

    await _openSiteActions(tester, '1');
    expect(find.byKey(const ValueKey('baota-site-toggle-1')), findsNothing);
    expect(repo.siteCalls, 0);
  });

  testWidgets('a disabled cron job can be enabled', (tester) async {
    final repo = _TabRepository(
      cronJobs: const [
        BaotaCronJob(id: '1', name: 'backup', status: '0', type: 'shell'),
      ],
    );
    await tester.pumpWidget(
      _host(const BaotaCronTab(serverId: 14), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('baota-cron-switch-1')));
    await tester.pumpAndSettle();

    expect(repo.cronCalls, 1);
    expect(repo.lastCronEnabled, isTrue);
    expect(find.text('Operation completed'), findsOneWidget);
    await _drainToast(tester);
  });

  testWidgets('a stopped container offers Start and sends the start action', (
    tester,
  ) async {
    final repo = _TabRepository(
      containers: const [
        BaotaDockerContainer(
          id: 'c1',
          name: 'idle-nginx',
          state: 'exited',
          image: 'nginx:1.27',
        ),
      ],
    );
    await tester.pumpWidget(
      _host(const BaotaContainersTab(serverId: 15), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('baota-container-toggle')));
    await tester.pumpAndSettle();

    expect(repo.dockerCalls, 1);
    expect(repo.lastDockerOperation, 'start');
    await _drainToast(tester);
  });

  testWidgets('a paused container disables start/stop but keeps restart', (
    tester,
  ) async {
    final repo = _TabRepository(
      containers: const [
        BaotaDockerContainer(
          id: 'c1',
          name: 'paused-nginx',
          state: 'paused',
          status: 'Up 5 minutes (Paused)',
          image: 'nginx:1.27',
        ),
      ],
    );
    await tester.pumpWidget(
      _host(const BaotaContainersTab(serverId: 16), overrides: [_repo(repo)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Start'), findsNothing);
    expect(find.text('Stop'), findsNothing);
    expect(find.text('Restart'), findsOneWidget);

    final toggle = tester.widget<CupertinoButton>(
      find.descendant(
        of: find.byKey(const ValueKey('baota-container-toggle')),
        matching: find.byType(CupertinoButton),
      ),
    );
    expect(toggle.onPressed, isNull);

    await tester.tap(
      find.byKey(const ValueKey('baota-container-toggle')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(repo.dockerCalls, 0);

    await tester.tap(find.byKey(const ValueKey('baota-container-restart')));
    await tester.pumpAndSettle();
    expect(repo.dockerCalls, 1);
    expect(repo.lastDockerOperation, 'restart');
    await _drainToast(tester);
  });
}
