import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/network/network_exceptions.dart';
import 'package:featherstack/domain/entities/dashboard.dart';
import 'package:featherstack/domain/entities/panel_edition.dart';
import 'package:featherstack/domain/entities/panel_type.dart';
import 'package:featherstack/domain/entities/server.dart';
import 'package:featherstack/presentation/common/components/skeleton_item.dart';
import 'package:featherstack/presentation/features/dashboard/models/dashboard_view_state.dart';
import 'package:featherstack/presentation/features/dashboard/models/disk_io_rate.dart';
import 'package:featherstack/presentation/features/dashboard/models/speed_point.dart';
import 'package:featherstack/presentation/features/dashboard/providers/dashboard_provider.dart';
import 'package:featherstack/presentation/features/dashboard/screens/dashboard_page.dart';
import 'package:featherstack/presentation/features/server_detail/providers/active_server_provider.dart';
import 'package:featherstack/presentation/features/servers/providers/servers_provider.dart';

/// 概览页状态测试。
///
/// 覆盖 AC-06 的五种状态：加载中、整页失败、正常数据、空/缺失数据、
/// 刷新中保留旧数据。同时检查宝塔面板徽标、版本与更新时间。
void main() {
  Server _server() {
    final server = Server()
      ..id = 1
      ..host = '127.0.0.1'
      ..port = 36745
      ..panelType = PanelType.baota
      ..panelEdition = PanelEdition.pro
      ..panelVersion = '13.2.0';
    server.name = '宝塔演示';
    return server;
  }

  const base = DashboardBase(
    hostname: 'demo-host',
    ipV4Addr: '10.0.0.8',
    os: 'Debian 12',
    platform: 'linux',
    platformFamily: 'debian',
    platformVersion: '12',
    prettyDistro: 'Debian 12',
    kernelArch: 'x86_64',
    kernelVersion: '6.1.0',
    cpuCores: 4,
    cpuLogicalCores: 4,
    cpuMhz: 2400,
    cpuModelName: 'vCPU',
    virtualizationSystem: 'kvm',
    systemProxy: '',
    websiteNumber: 3,
    databaseNumber: 1,
    cronjobNumber: 2,
    appInstalledNumber: 5,
    agentNumber: 0,
  );

  const disk = DiskUsage(
    path: '/',
    device: '/dev/vda1',
    fsType: 'ext4',
    total: 100 * 1024 * 1024 * 1024,
    used: 42 * 1024 * 1024 * 1024,
    free: 58 * 1024 * 1024 * 1024,
    usedPercent: 42,
    inodesTotal: 1000,
    inodesUsed: 100,
    inodesFree: 900,
    inodesUsedPercent: 10,
  );

  const current = DashboardCurrent(
    uptimeSeconds: 90120,
    timeSinceUptime: '1天1小时',
    shotTime: '',
    procs: 128,
    load1: 0.4,
    load5: 0.3,
    load15: 0.2,
    loadUsagePercent: 20,
    cpuTotal: 4,
    cpuUsed: 1.68,
    cpuUsedPercent: 42,
    cpuPercent: [40, 42],
    cpuDetailedPercent: [40, 42],
    memoryTotal: 2048 * 1024 * 1024,
    memoryUsed: 1126 * 1024 * 1024,
    memoryFree: 922 * 1024 * 1024,
    memoryAvailable: 1200 * 1024 * 1024,
    memoryCache: 200 * 1024 * 1024,
    memoryUsedPercent: 55,
    swapMemoryTotal: 0,
    swapMemoryUsed: 0,
    swapMemoryAvailable: 0,
    swapMemoryUsedPercent: 0,
    netBytesSent: 8192,
    netBytesRecv: 16384,
    ioCount: 10,
    ioReadBytes: 4096,
    ioReadTime: 1,
    ioWriteBytes: 2048,
    ioWriteTime: 1,
    disks: [disk],
    topCpuItems: [],
    topMemItems: [],
    gpus: [],
    xpus: [],
  );

  DashboardViewState state() {
    final now = DateTime.now();
    return DashboardViewState(
      dashboard: const Dashboard(base: base, current: current),
      downloadHistory: [SpeedPoint(2048, now)],
      uploadHistory: [SpeedPoint(1024, now)],
      now: now,
      ioOptions: const ['all'],
      netOptions: const ['all'],
      selectedIoOption: 'all',
      selectedNetOption: 'all',
      ioRate: const DiskIoRate.zero(),
      lastFetchMs: 12,
      cpuHistory: [SpeedPoint(40, now), SpeedPoint(42, now)],
      memoryHistory: [SpeedPoint(55, now), SpeedPoint(55, now)],
    );
  }

  Widget _app(_FakeDashboardController controller, {int serverId = 1}) {
    return ProviderScope(
      overrides: [
        activeServerIdProvider.overrideWithValue(serverId),
        serversNotifierProvider.overrideWith(
          () => _FakeServersNotifier([_server()]),
        ),
        dashboardControllerProvider.overrideWith(() => controller),
      ],
      child: CupertinoApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const CupertinoPageScaffold(child: DashboardPage()),
      ),
    );
  }

  testWidgets('loading state renders skeletons', (tester) async {
    final controller = _FakeDashboardController(const AsyncValue.loading());
    await tester.pumpWidget(_app(controller));
    await tester.pump();

    expect(find.byType(SkeletonItem), findsWidgets);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('加载概览失败'), findsNothing);

    await _dispose(tester);
  });

  testWidgets('full failure shows the error state and retry works', (
    tester,
  ) async {
    final controller = _FakeDashboardController(
      AsyncValue.error(
        const ServerException('宝塔面板错误: 500', statusCode: 500),
        StackTrace.empty,
      ),
    );
    await tester.pumpWidget(_app(controller));
    await tester.pump();

    expect(find.text('加载概览失败'), findsOneWidget);
    expect(find.textContaining('宝塔面板错误'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(controller.refreshCalls, 1);

    await _dispose(tester);
  });

  testWidgets('data state shows metrics, panel badge and updated time', (
    tester,
  ) async {
    final controller = _FakeDashboardController(AsyncValue.data(state()));
    await tester.pumpWidget(_app(controller));
    await tester.pump();

    expect(find.text('宝塔演示'), findsOneWidget);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('内存'), findsOneWidget);
    expect(find.text('磁盘'), findsOneWidget);
    expect(find.text('网络'), findsOneWidget);
    expect(find.text('42%'), findsWidgets);
    expect(find.text('宝塔面板'), findsOneWidget);
    expect(find.text('专业版'), findsOneWidget);
    expect(find.textContaining('更新于'), findsWidgets);
    expect(find.text('加载概览失败'), findsNothing);

    await _dispose(tester);
  });

  testWidgets('empty data uses placeholders without failing', (tester) async {
    final controller = _FakeDashboardController(
      AsyncValue.data(DashboardViewState.dummy()),
    );
    await tester.pumpWidget(_app(controller));
    await tester.pump();

    expect(find.text('CPU'), findsOneWidget);
    // 没有磁盘数据时用 `--`，而不是伪造成 0%。
    expect(find.text('--'), findsWidgets);
    expect(find.text('加载概览失败'), findsNothing);
    expect(tester.takeException(), isNull);

    await _dispose(tester);
  });

  testWidgets('refresh keeps the previous data visible', (tester) async {
    final initial = state();
    final controller = _FakeDashboardController(AsyncValue.data(initial));
    await tester.pumpWidget(_app(controller));
    await tester.pump();
    expect(find.text('宝塔演示'), findsOneWidget);

    controller.emit(
      AsyncValue<DashboardViewState>.loading().copyWithPrevious(
        AsyncValue<DashboardViewState>.data(initial),
      ),
    );
    await tester.pump();

    expect(find.text('宝塔演示'), findsOneWidget);
    expect(find.text('42%'), findsWidgets);
    expect(find.text('加载概览失败'), findsNothing);

    await _dispose(tester);
  });

  testWidgets('a missing active server does not blank the whole overview', (
    tester,
  ) async {
    // 旧实现用 firstWhere 且没有 orElse：活动服务器被删除/切换时，
    // 整个 1Panel 概览会因为 StateError 变成一片灰。
    final controller = _FakeDashboardController(AsyncValue.data(state()));
    await tester.pumpWidget(_app(controller, serverId: 999));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('42%'), findsWidgets);

    await _dispose(tester);
  });
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

class _FakeServersNotifier extends ServersNotifier {
  _FakeServersNotifier(this.servers);

  final List<Server> servers;

  @override
  Future<List<Server>> build() async => servers;
}

class _FakeDashboardController extends DashboardController {
  _FakeDashboardController(this.initial);

  final AsyncValue<DashboardViewState> initial;
  int refreshCalls = 0;

  @override
  Future<DashboardViewState> build() {
    return initial.when(
      data: (value) async => value,
      error: (error, stack) => Future<DashboardViewState>.error(error, stack),
      loading: () => Completer<DashboardViewState>().future,
    );
  }

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }

  @override
  Future<void> refreshCurrent() async {
    refreshCalls++;
  }

  void emit(AsyncValue<DashboardViewState> value) {
    state = value;
  }
}
