import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/domain/entities/dashboard.dart';
import 'package:featherstack/domain/entities/panel_edition.dart';
import 'package:featherstack/domain/entities/panel_type.dart';
import 'package:featherstack/presentation/common/components/panel_badge.dart';
import 'package:featherstack/presentation/features/dashboard/models/speed_point.dart';
import 'package:featherstack/presentation/features/dashboard/widgets/dashboard_metric_grid.dart';

DashboardCurrent _current({
  double cpuUsedPercent = 20,
  double memoryUsedPercent = 50,
  double cpuUsed = 0.4,
}) {
  return DashboardCurrent(
    uptimeSeconds: 3600,
    timeSinceUptime: '1小时',
    shotTime: '',
    procs: 42,
    load1: 0.4,
    load5: 0.2,
    load15: 0.1,
    loadUsagePercent: 20,
    cpuTotal: 2,
    cpuUsed: cpuUsed,
    cpuUsedPercent: cpuUsedPercent,
    cpuPercent: [18, 22],
    cpuDetailedPercent: [18, 22],
    memoryTotal: 1024 * 1024 * 1024,
    memoryUsed: 512 * 1024 * 1024,
    memoryFree: 512 * 1024 * 1024,
    memoryAvailable: 600 * 1024 * 1024,
    memoryCache: 100 * 1024 * 1024,
    memoryUsedPercent: memoryUsedPercent,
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
}

const _base = DashboardBase(
  hostname: 'demo',
  ipV4Addr: '10.0.0.1',
  os: 'Debian 12',
  platform: 'linux',
  platformFamily: 'debian',
  platformVersion: '12',
  prettyDistro: 'Debian 12',
  kernelArch: 'x86_64',
  kernelVersion: '',
  cpuCores: 2,
  cpuLogicalCores: 2,
  cpuMhz: 0,
  cpuModelName: 'vCPU',
  virtualizationSystem: '',
  systemProxy: '',
  websiteNumber: 1,
  databaseNumber: 0,
  cronjobNumber: 0,
  appInstalledNumber: 0,
  agentNumber: 0,
);

Widget _wrap(Widget child) {
  return CupertinoApp(
    locale: const Locale('zh'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: CupertinoPageScaffold(
      child: Center(child: SizedBox(width: 343, child: child)),
    ),
  );
}

void main() {
  testWidgets('metric grid renders CPU, memory, disk and network tiles', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        DashboardMetricGrid(
          base: _base,
          current: _current(),
          disk: const DiskUsage(
            path: '/',
            device: '/dev/vda1',
            fsType: 'ext4',
            total: 100 * 1024 * 1024 * 1024,
            used: 40 * 1024 * 1024 * 1024,
            free: 60 * 1024 * 1024 * 1024,
            usedPercent: 40,
            inodesTotal: 0,
            inodesUsed: 0,
            inodesFree: 0,
            inodesUsedPercent: 0,
          ),
          cpuHistory: const [],
          memoryHistory: const [],
          downloadSpeed: 1024,
          uploadSpeed: 512,
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('内存'), findsOneWidget);
    expect(find.text('磁盘'), findsOneWidget);
    expect(find.text('网络'), findsOneWidget);
    expect(find.text('20%'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('metric grid stays overflow-free on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        DashboardMetricGrid(
          base: _base,
          current: _current(),
          disk: null,
          cpuHistory: const [],
          memoryHistory: const [],
          downloadSpeed: 0,
          uploadSpeed: 0,
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('non-finite panel values show as unknown instead of NaN', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        DashboardMetricGrid(
          base: _base,
          current: _current(
            cpuUsedPercent: double.nan,
            memoryUsedPercent: double.infinity,
            cpuUsed: double.nan,
          ),
          disk: const DiskUsage(
            path: '/',
            device: '/dev/vda1',
            fsType: 'ext4',
            total: 0,
            used: 0,
            free: 0,
            usedPercent: double.nan,
            inodesTotal: 0,
            inodesUsed: 0,
            inodesFree: 0,
            inodesUsedPercent: 0,
          ),
          cpuHistory: [
            SpeedPoint(double.nan, DateTime(2026, 12, 1)),
            SpeedPoint(double.infinity, DateTime(2026, 12, 1)),
          ],
          memoryHistory: const [],
          downloadSpeed: double.nan,
          uploadSpeed: double.infinity,
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.textContaining('NaN'), findsNothing);
    expect(find.textContaining('Infinity'), findsNothing);
    expect(find.text('--'), findsWidgets);
  });

  testWidgets('panel badge shows product and edition', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const PanelBadge(panelType: PanelType.baota, edition: PanelEdition.pro),
      ),
    );

    expect(find.text('宝塔面板'), findsOneWidget);
    expect(find.text('专业版'), findsOneWidget);
  });
}
