import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mono_dash/core/localization/generated/app_localizations.dart';
import 'package:mono_dash/domain/entities/dashboard.dart';
import 'package:mono_dash/domain/entities/panel_type.dart';
import 'package:mono_dash/domain/entities/server.dart';
import 'package:mono_dash/presentation/features/dashboard/models/dashboard_view_state.dart';
import 'package:mono_dash/presentation/features/dashboard/models/disk_io_rate.dart';
import 'package:mono_dash/presentation/features/dashboard/models/speed_point.dart';
import 'package:mono_dash/presentation/features/dashboard/providers/dashboard_provider.dart';
import 'package:mono_dash/presentation/features/server_detail/providers/active_server_provider.dart';
import 'package:mono_dash/presentation/features/server_detail/screens/server_detail_page.dart';
import 'package:mono_dash/presentation/features/servers/providers/servers_provider.dart';

/// 1Panel 服务器详情页回归测试。
///
/// 用户反馈「1Panel 打开后一片灰」。灰屏在 release 构建里通常意味着 build
/// 抛异常（release 的 ErrorWidget 是一块灰）。这里用一台 1Panel 服务器
/// 真实构建整个详情页，确保概览、标题栏和悬浮 Tab 都能正常渲染。
void main() {
  Server _onePanelServer() {
    final server = Server()
      ..id = 42
      ..host = '10.0.0.42'
      ..port = 9999
      ..panelType = PanelType.onePanel;
    server.name = '1Panel 生产';
    return server;
  }

  const base = DashboardBase(
    hostname: 'prod-host',
    ipV4Addr: '10.0.0.42',
    os: 'Debian 12',
    platform: 'linux',
    platformFamily: 'debian',
    platformVersion: '12',
    prettyDistro: 'Debian 12',
    kernelArch: 'x86_64',
    kernelVersion: '6.1.0',
    cpuCores: 2,
    cpuLogicalCores: 2,
    cpuMhz: 2400,
    cpuModelName: 'vCPU',
    virtualizationSystem: 'kvm',
    systemProxy: '',
    websiteNumber: 1,
    databaseNumber: 0,
    cronjobNumber: 0,
    appInstalledNumber: 0,
    agentNumber: 0,
  );

  const current = DashboardCurrent(
    uptimeSeconds: 3600,
    timeSinceUptime: '1小时',
    shotTime: '',
    procs: 64,
    load1: 0.2,
    load5: 0.1,
    load15: 0.1,
    loadUsagePercent: 10,
    cpuTotal: 2,
    cpuUsed: 0.3,
    cpuUsedPercent: 15,
    cpuPercent: [12, 15],
    cpuDetailedPercent: [12, 15],
    memoryTotal: 1024 * 1024 * 1024,
    memoryUsed: 512 * 1024 * 1024,
    memoryFree: 512 * 1024 * 1024,
    memoryAvailable: 600 * 1024 * 1024,
    memoryCache: 100 * 1024 * 1024,
    memoryUsedPercent: 50,
    swapMemoryTotal: 0,
    swapMemoryUsed: 0,
    swapMemoryAvailable: 0,
    swapMemoryUsedPercent: 0,
    netBytesSent: 2048,
    netBytesRecv: 4096,
    ioCount: 0,
    ioReadBytes: 0,
    ioReadTime: 0,
    ioWriteBytes: 0,
    ioWriteTime: 0,
    disks: [],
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
      lastFetchMs: 8,
      cpuHistory: [SpeedPoint(12, now), SpeedPoint(15, now)],
      memoryHistory: [SpeedPoint(50, now), SpeedPoint(50, now)],
    );
  }

  Widget app({int serverId = 42}) {
    return ProviderScope(
      overrides: [
        activeServerIdProvider.overrideWithValue(serverId),
        serversNotifierProvider.overrideWith(
          () => _FakeServersNotifier([_onePanelServer()]),
        ),
        dashboardControllerProvider.overrideWith(
          () => _FakeDashboardController(AsyncValue.data(state())),
        ),
      ],
      child: CupertinoApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const ServerDetailPage(),
      ),
    );
  }

  testWidgets('a 1Panel server detail page renders instead of a gray screen', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('1Panel 生产'), findsWidgets);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('内存'), findsOneWidget);
    expect(find.text('磁盘'), findsOneWidget);
    expect(find.text('网络'), findsOneWidget);
    expect(find.byType(ServerDetailPage), findsOneWidget);

    await _dispose(tester);
  });

  testWidgets('a missing active server still renders the 1Panel detail page', (
    tester,
  ) async {
    // 活动服务器被删除或列表尚未同步时，旧实现会因 firstWhere 抛
    // StateError，release 包表现为整页灰色。
    await tester.pumpWidget(app(serverId: 999));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('内存'), findsOneWidget);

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

  @override
  Future<DashboardViewState> build() {
    return initial.when(
      data: (value) async => value,
      error: (error, stack) => Future<DashboardViewState>.error(error, stack),
      loading: () => Completer<DashboardViewState>().future,
    );
  }

  @override
  Future<void> refresh() async {}

  @override
  Future<void> refreshCurrent() async {}

  @override
  Future<void> refreshBase() async {}
}
