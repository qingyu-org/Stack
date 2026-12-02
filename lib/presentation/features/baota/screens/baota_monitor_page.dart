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

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      setState(() => _updatedAt = DateTime.now());
      ref.invalidate(baotaOverviewProvider(widget.serverId));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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
            action: () {
              setState(() => _updatedAt = DateTime.now());
              ref.invalidate(baotaOverviewProvider(widget.serverId));
            },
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
                  _LoadCard(overview: overview),
                  _DiskCard(disks: overview.disks),
                  _NetworkCard(overview: overview),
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
        ],
      ),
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
