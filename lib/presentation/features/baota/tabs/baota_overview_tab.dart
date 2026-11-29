import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatter.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/components/info_panel.dart';
import '../../dashboard/widgets/info_card.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

class BaotaOverviewTab extends ConsumerWidget {
  const BaotaOverviewTab({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(baotaOverviewProvider(serverId));
    return overview.when(
      loading: () => const BaotaLoadingView(),
      error: (error, _) => BaotaErrorView(
        error: error,
        onRetry: () => ref.invalidate(baotaOverviewProvider(serverId)),
      ),
      data: (data) => CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          CupertinoSliverRefreshControl(
            onRefresh: () =>
                ref.refresh(baotaOverviewProvider(serverId).future),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
            sliver: SliverList.list(children: [_OverviewBody(overview: data)]),
          ),
        ],
      ),
    );
  }
}

class _OverviewBody extends StatelessWidget {
  const _OverviewBody({required this.overview});

  final BaotaOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final unknown = l10n.common_unknown;

    final metaRows = <(String, String)>[
      (
        l10n.baota_overviewHostname,
        overview.hostname.isEmpty ? unknown : overview.hostname,
      ),
      (
        l10n.baota_overviewSystem,
        overview.system.isEmpty ? unknown : overview.system,
      ),
      (
        l10n.baota_overviewCores,
        overview.cpuCores == null ? unknown : '${overview.cpuCores}',
      ),
      (
        l10n.baota_overviewUptime,
        overview.uptime.isEmpty ? unknown : overview.uptime,
      ),
      (
        l10n.baota_overviewLoad,
        (overview.load1 == null &&
                overview.load5 == null &&
                overview.load15 == null)
            ? unknown
            : '${_two(overview.load1)} / ${_two(overview.load5)} / '
                  '${_two(overview.load15)}',
      ),
    ];

    final memoryTotal = overview.memoryTotalMb;
    final memoryUsed = overview.memoryUsedMb;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoCard(
          title: l10n.baota_overviewSystemTitle,
          icon: TablerIcons.server,
          rows: metaRows,
        ),
        const SizedBox(height: 12),
        _MetricCard(
          title: l10n.baota_overviewCpu,
          icon: TablerIcons.cpu,
          value: overview.cpuUsagePercent == null
              ? unknown
              : '${overview.cpuUsagePercent!.toStringAsFixed(1)}%',
          percent: overview.cpuUsagePercent,
          color: CupertinoColors.systemBlue.resolveFrom(context),
        ),
        const SizedBox(height: 12),
        _MetricCard(
          title: l10n.baota_overviewMemory,
          icon: TablerIcons.cpu_2,
          value: memoryTotal == null || memoryUsed == null
              ? unknown
              : '${Formatter.adaptiveBytes(memoryUsed * 1024 * 1024)} / '
                    '${Formatter.adaptiveBytes(memoryTotal * 1024 * 1024)}',
          percent: overview.memoryUsedPercent,
          color: CupertinoColors.systemPurple.resolveFrom(context),
        ),
        const SizedBox(height: 12),
        if (overview.disks.isEmpty)
          _MetricCard(
            title: l10n.baota_overviewDisk,
            icon: TablerIcons.device_sd_card,
            value: unknown,
            percent: null,
            color: CupertinoColors.systemOrange.resolveFrom(context),
          )
        else
          for (final disk in overview.disks) ...[
            _MetricCard(
              title: '${l10n.baota_overviewDisk} · ${disk.path}',
              icon: TablerIcons.device_sd_card,
              value: disk.usedPercent == null
                  ? unknown
                  : '${disk.usedPercent!.toStringAsFixed(1)}%'
                        '${disk.usedGb == null || disk.totalGb == null ? '' : ' · ${disk.usedGb!.toStringAsFixed(1)} / ${disk.totalGb!.toStringAsFixed(1)} GB'}',
              percent: disk.usedPercent,
              color: CupertinoColors.systemOrange.resolveFrom(context),
            ),
            const SizedBox(height: 12),
          ],
        _MetricCard(
          title: l10n.baota_overviewNetwork,
          icon: TablerIcons.arrows_up_down,
          value: (overview.networkUp == null && overview.networkDown == null)
              ? unknown
              : '↑${Formatter.adaptiveBytes(overview.networkUp ?? 0)}  '
                    '↓${Formatter.adaptiveBytes(overview.networkDown ?? 0)}',
          percent: null,
          color: CupertinoColors.systemGreen.resolveFrom(context),
        ),
      ],
    );
  }

  static String _two(double? value) =>
      value == null ? '--' : value.toStringAsFixed(2);
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.icon,
    required this.value,
    required this.percent,
    required this.color,
  });

  final String title;
  final IconData icon;
  final String value;
  final double? percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = percent == null ? null : (percent! / 100).clamp(0.0, 1.0);
    return InfoPanel(
      title: title,
      icon: icon,
      iconColor: color,
      trailing: Text(
        value,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.label(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              children: [
                Container(
                  height: 6,
                  color: AppColors.tertiaryBackground(context),
                ),
                if (ratio != null)
                  FractionallySizedBox(
                    widthFactor: ratio,
                    child: Container(height: 6, color: color),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            percent == null ? context.l10n.baota_unavailable : '',
            style: TextStyle(
              fontSize: 10,
              height: 1.2,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }
}
