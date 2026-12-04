import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatter.dart';
import '../../../../data/dto/baota/baota_overview_dto.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';

/// 宝塔系统监控：每 5 秒刷新一次 CPU、内存、负载、磁盘与网络。
///
/// 概览页的仪表盘负责趋势图；这里给出当前值的紧凑视图，适合在手机上
/// 快速确认资源占用。
class BaotaMonitorPage extends ConsumerStatefulWidget {
  const BaotaMonitorPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaMonitorPage> createState() => _BaotaMonitorPageState();
}

class _BaotaMonitorPageState extends ConsumerState<BaotaMonitorPage> {
  Timer? _timer;
  DateTime _updatedAt = DateTime.now();
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _scheduleRefresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _scheduleRefresh() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 5), _refresh);
  }

  /// 串行刷新：上一轮请求结束后再排下一轮，避免慢面板上请求叠加。
  Future<void> _refresh() async {
    if (_refreshing || !mounted) return;
    _refreshing = true;
    setState(() => _updatedAt = DateTime.now());
    ref.invalidate(baotaOverviewProvider(widget.serverId));
    try {
      await ref.read(baotaOverviewProvider(widget.serverId).future);
    } catch (_) {
      // 错误由 provider 的 AsyncValue 呈现在页面上，这里只负责排下一轮。
    } finally {
      _refreshing = false;
      if (mounted) _scheduleRefresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaOverviewProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_monitorTitle,
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: _refresh,
          ),
        ],
      ),
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: FrostedScaffold.contentTopPadding(context) + 8,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
            sliver: async.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 5,
                itemHeight: 96,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.activity,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () =>
                        ref.invalidate(baotaOverviewProvider(widget.serverId)),
                  ),
                ),
              ),
              data: (overview) => SliverList.list(
                children: [
                  _ResourceCard(
                    icon: TablerIcons.cpu,
                    color: CupertinoColors.systemBlue,
                    title: l10n.baota_monitorCpu,
                    value: overview.cpuUsagePercent == null
                        ? '--'
                        : Formatter.percent(overview.cpuUsagePercent!),
                    progress: overview.cpuUsagePercent,
                    detail: overview.cpuCores == null
                        ? null
                        : l10n.baota_monitorCores(overview.cpuCores!),
                  ),
                  _ResourceCard(
                    icon: TablerIcons.server,
                    color: CupertinoColors.systemPurple,
                    title: l10n.baota_monitorMemory,
                    value: _memoryLabel(overview),
                    progress: overview.memoryUsedPercent,
                    detail:
                        overview.memoryTotalMb == null ||
                            overview.memoryUsedMb == null
                        ? null
                        : '${Formatter.compactBytes(overview.memoryUsedMb! * 1024 * 1024)} / '
                              '${Formatter.compactBytes(overview.memoryTotalMb! * 1024 * 1024)}',
                  ),
                  _CpuBreakdownCard(times: overview.cpuTimes),
                  _MemoryBreakdownCard(overview: overview),
                  _LoadCard(overview: overview),
                  _DiskCard(disks: overview.disks),
                  _DiskIoCard(diskIo: overview.diskIo),
                  _NetworkCard(overview: overview),
                  _NetworkInterfacesCard(
                    interfaces: overview.networkInterfaces,
                  ),
                  _SystemInfoCard(overview: overview),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                    child: Row(
                      children: [
                        Icon(
                          TablerIcons.refresh_dot,
                          size: 13,
                          color: AppColors.tertiaryLabel(context),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          l10n.baota_monitorUpdated(_timeLabel(_updatedAt)),
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.tertiaryLabel(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _timeLabel(DateTime value) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(value.hour)}:${two(value.minute)}:${two(value.second)}';
  }

  static String _memoryLabel(BaotaOverview overview) {
    final percent = overview.memoryUsedPercent;
    return percent == null ? '--' : Formatter.percent(percent);
  }
}

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.progress,
    this.detail,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String value;
  final double? progress;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final resolved = CupertinoDynamicColor.resolve(color, context);
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: resolved),
              const SizedBox(width: 7),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
              const Spacer(),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 10),
            _ProgressBar(progress: progress! / 100, color: resolved),
          ],
          if (detail != null) ...[
            const SizedBox(height: 6),
            Text(
              detail!,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Container(
        height: 6,
        color: AppColors.separator(context).withValues(alpha: 0.18),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: progress.clamp(0, 1),
          child: ColoredBox(color: color),
        ),
      ),
    );
  }
}

class _LoadCard extends StatelessWidget {
  const _LoadCard({required this.overview});

  final BaotaOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final values = [overview.load1, overview.load5, overview.load15];
    if (values.every((value) => value == null)) {
      return const SizedBox.shrink();
    }
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                TablerIcons.gauge,
                size: 16,
                color: CupertinoColors.systemOrange.resolveFrom(context),
              ),
              const SizedBox(width: 7),
              Text(
                l10n.baota_monitorLoad,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.tertiaryBackground(
                        context,
                      ).withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      children: [
                        Text(
                          values[i]?.toStringAsFixed(2) ?? '--',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.label(context),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${i + 1} min',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.tertiaryLabel(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (overview.loadLimit != null || overview.loadSafe != null) ...[
            const SizedBox(height: 9),
            Row(
              children: [
                if (overview.loadLimit != null)
                  Text(
                    l10n.baota_monitorLoadLimit(overview.loadLimit!),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                if (overview.loadSafe != null) ...[
                  if (overview.loadLimit != null) const SizedBox(width: 10),
                  Text(
                    l10n.baota_monitorLoadSafe(
                      overview.loadSafe!.toStringAsFixed(1),
                    ),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (overview.load1 != null &&
              overview.loadLimit != null &&
              overview.loadLimit! > 0) ...[
            const SizedBox(height: 7),
            _ProgressBar(
              progress: overview.load1! / overview.loadLimit!,
              color: CupertinoColors.systemOrange.resolveFrom(context),
            ),
          ],
        ],
      ),
    );
  }
}

class _CpuBreakdownCard extends StatelessWidget {
  const _CpuBreakdownCard({required this.times});

  final BaotaCpuTimes? times;

  @override
  Widget build(BuildContext context) {
    final value = times;
    if (value == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final rows = <(String, double?, Color)>[
      (
        l10n.baota_monitorCpuUser,
        value.user,
        CupertinoColors.systemBlue.resolveFrom(context),
      ),
      (
        l10n.baota_monitorCpuSystem,
        value.system,
        CupertinoColors.systemPurple.resolveFrom(context),
      ),
      (
        l10n.baota_monitorCpuIoWait,
        value.iowait,
        CupertinoColors.systemOrange.resolveFrom(context),
      ),
      (
        l10n.baota_monitorCpuIdle,
        value.idle,
        CupertinoColors.systemGreen.resolveFrom(context),
      ),
    ];
    if (rows.every((row) => row.$2 == null)) {
      return const SizedBox.shrink();
    }
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MonitorTitle(
            icon: TablerIcons.cpu,
            color: CupertinoColors.systemBlue.resolveFrom(context),
            title: l10n.baota_monitorCpuBreakdown,
          ),
          const SizedBox(height: 9),
          for (final row in rows)
            if (row.$2 != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  children: [
                    SizedBox(
                      width: 58,
                      child: Text(
                        row.$1,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _ProgressBar(
                        progress: (row.$2! / 100).clamp(0, 1),
                        color: row.$3,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 48,
                      child: Text(
                        Formatter.percent(row.$2!),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _MemoryBreakdownCard extends StatelessWidget {
  const _MemoryBreakdownCard({required this.overview});

  final BaotaOverview overview;

  @override
  Widget build(BuildContext context) {
    if (overview.memoryBuffersMb == null &&
        overview.memoryCachedMb == null &&
        overview.memoryAvailableMb == null) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final items = <(String, int?, Color)>[
      (
        l10n.baota_monitorMemoryBuffers,
        overview.memoryBuffersMb,
        CupertinoColors.systemTeal.resolveFrom(context),
      ),
      (
        l10n.baota_monitorMemoryCached,
        overview.memoryCachedMb,
        CupertinoColors.systemIndigo.resolveFrom(context),
      ),
      (
        l10n.baota_monitorMemoryAvailable,
        overview.memoryAvailableMb,
        CupertinoColors.systemGreen.resolveFrom(context),
      ),
    ];
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MonitorTitle(
            icon: TablerIcons.server,
            color: CupertinoColors.systemPurple.resolveFrom(context),
            title: l10n.baota_monitorMemoryBreakdown,
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(width: 7),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: items[i].$3.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, color: items[i].$3),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].$2 == null
                              ? '--'
                              : Formatter.compactBytes(
                                  items[i].$2! * 1024 * 1024,
                                ),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.label(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MonitorTitle extends StatelessWidget {
  const _MonitorTitle({
    required this.icon,
    required this.color,
    required this.title,
  });

  final IconData icon;
  final Color color;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 7),
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      ],
    );
  }
}

class _DiskCard extends StatelessWidget {
  const _DiskCard({required this.disks});

  final List<BaotaDisk> disks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (disks.isEmpty) return const SizedBox.shrink();
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                TablerIcons.device_floppy,
                size: 16,
                color: CupertinoColors.systemTeal.resolveFrom(context),
              ),
              const SizedBox(width: 7),
              Text(
                l10n.baota_monitorDisk,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final disk in disks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          disk.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.label(context),
                          ),
                        ),
                      ),
                      Text(
                        disk.usedPercent == null
                            ? '--'
                            : Formatter.percent(disk.usedPercent!),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  if (disk.usedPercent != null)
                    _ProgressBar(
                      progress: disk.usedPercent! / 100,
                      color: CupertinoColors.systemTeal.resolveFrom(context),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _NetworkCard extends StatelessWidget {
  const _NetworkCard({required this.overview});

  final BaotaOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                TablerIcons.network,
                size: 16,
                color: CupertinoColors.systemGreen.resolveFrom(context),
              ),
              const SizedBox(width: 7),
              Text(
                l10n.baota_monitorNetwork,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _NetworkValue(
                  icon: TablerIcons.arrow_up,
                  label: l10n.baota_monitorUplink,
                  value: overview.networkUpKb == null
                      ? '--'
                      : Formatter.compactSpeed(overview.networkUpKb! * 1024),
                  color: CupertinoColors.systemOrange,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NetworkValue(
                  icon: TablerIcons.arrow_down,
                  label: l10n.baota_monitorDownlink,
                  value: overview.networkDownKb == null
                      ? '--'
                      : Formatter.compactSpeed(overview.networkDownKb! * 1024),
                  color: CupertinoColors.systemGreen,
                ),
              ),
            ],
          ),
          if (overview.upTotalBytes != null ||
              overview.downTotalBytes != null) ...[
            const SizedBox(height: 8),
            Text(
              '${l10n.baota_monitorTotal} · ↑ '
              '${Formatter.compactBytes(overview.upTotalBytes ?? 0)}  ↓ '
              '${Formatter.compactBytes(overview.downTotalBytes ?? 0)}',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DiskIoCard extends StatefulWidget {
  const _DiskIoCard({required this.diskIo});

  final List<BaotaDiskIo> diskIo;

  @override
  State<_DiskIoCard> createState() => _DiskIoCardState();
}

class _DiskIoCardState extends State<_DiskIoCard> {
  Map<String, BaotaDiskIo> _previous = const {};
  DateTime? _at;
  Map<String, ({double read, double write})> _rates = const {};

  @override
  void initState() {
    super.initState();
    _capture(initial: true);
  }

  @override
  void didUpdateWidget(covariant _DiskIoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.diskIo, widget.diskIo)) _capture(initial: false);
  }

  void _capture({required bool initial}) {
    final now = DateTime.now();
    if (!initial && _at != null) {
      final seconds = now.difference(_at!).inMilliseconds / 1000;
      if (seconds > 0) {
        final rates = <String, ({double read, double write})>{};
        for (final disk in widget.diskIo) {
          final prev = _previous[disk.name];
          if (prev == null) continue;
          // 计数器回绕或容器重置时可能变小，按 0 处理，避免出现负速率。
          rates[disk.name] = (
            read: ((disk.readBytes - prev.readBytes) / seconds).clamp(
              0,
              double.infinity,
            ),
            write: ((disk.writeBytes - prev.writeBytes) / seconds).clamp(
              0,
              double.infinity,
            ),
          );
        }
        _rates = rates;
      }
    }
    _previous = {for (final disk in widget.diskIo) disk.name: disk};
    _at = now;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.diskIo.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MonitorTitle(
            icon: TablerIcons.database_export,
            color: CupertinoColors.systemPink.resolveFrom(context),
            title: l10n.baota_monitorDiskIo,
          ),
          const SizedBox(height: 8),
          for (final disk in widget.diskIo)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          disk.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.label(context),
                          ),
                        ),
                      ),
                      Text(
                        '${l10n.baota_monitorTotal} ${Formatter.compactBytes(disk.readBytes + disk.writeBytes)}',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _IoValue(
                        icon: TablerIcons.arrow_down,
                        label: l10n.baota_monitorDiskRead,
                        value: _rateText(_rates[disk.name]?.read),
                        color: CupertinoColors.systemTeal,
                      ),
                      const SizedBox(width: 8),
                      _IoValue(
                        icon: TablerIcons.arrow_up,
                        label: l10n.baota_monitorDiskWrite,
                        value: _rateText(_rates[disk.name]?.write),
                        color: CupertinoColors.systemPink,
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _rateText(double? value) {
    if (value == null) return '--';
    return Formatter.compactSpeed(value);
  }
}

class _IoValue extends StatelessWidget {
  const _IoValue({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final CupertinoDynamicColor color;

  @override
  Widget build(BuildContext context) {
    final resolved = color.resolveFrom(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: resolved.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 12, color: resolved),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
            const Spacer(),
            Text(
              value,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.label(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NetworkInterfacesCard extends StatelessWidget {
  const _NetworkInterfacesCard({required this.interfaces});

  final List<BaotaNetworkInterface> interfaces;

  @override
  Widget build(BuildContext context) {
    if (interfaces.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MonitorTitle(
            icon: TablerIcons.network,
            color: CupertinoColors.systemGreen.resolveFrom(context),
            title: l10n.baota_monitorInterfaces,
          ),
          const SizedBox(height: 8),
          for (final item in interfaces)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 62,
                    child: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.label(context),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '↑ ${item.upKb == null ? '--' : Formatter.compactSpeed(item.upKb! * 1024)}   '
                      '↓ ${item.downKb == null ? '--' : Formatter.compactSpeed(item.downKb! * 1024)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryLabel(context),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Text(
                    item.upTotalBytes == null && item.downTotalBytes == null
                        ? ''
                        : '${l10n.baota_monitorTotal} ${Formatter.compactBytes((item.upTotalBytes ?? 0) + (item.downTotalBytes ?? 0))}',
                    style: TextStyle(
                      fontSize: 9.5,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SystemInfoCard extends StatelessWidget {
  const _SystemInfoCard({required this.overview});

  final BaotaOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = <(String, String, IconData)>[
      if (overview.version.isNotEmpty)
        (l10n.baota_monitorPanelVersion, overview.version, TablerIcons.tag),
      if (overview.uptime.isNotEmpty)
        (l10n.baota_monitorUptime, overview.uptime, TablerIcons.clock),
      if (overview.siteCount != null)
        (
          l10n.baota_monitorSites,
          '${overview.siteCount}',
          TablerIcons.world_www,
        ),
      if (overview.databaseCount != null)
        (
          l10n.baota_monitorDatabases,
          '${overview.databaseCount}',
          TablerIcons.database,
        ),
      if (overview.dockerRunning != null)
        (
          l10n.baota_monitorDockerRunning,
          overview.dockerRunning!
              ? l10n.baota_statusRunning
              : l10n.baota_statusStopped,
          TablerIcons.brand_docker,
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MonitorTitle(
            icon: TablerIcons.info_square,
            color: CupertinoColors.systemIndigo.resolveFrom(context),
            title: l10n.baota_monitorSystemInfo,
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in items)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.tertiaryBackground(
                      context,
                    ).withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        item.$3,
                        size: 12,
                        color: AppColors.tertiaryLabel(context),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${item.$1} ',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ),
                      Text(
                        item.$2,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NetworkValue extends StatelessWidget {
  const _NetworkValue({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final resolved = CupertinoDynamicColor.resolve(color, context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.tertiaryBackground(context).withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: resolved),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.label(context),
            ),
          ),
        ],
      ),
    );
  }
}
