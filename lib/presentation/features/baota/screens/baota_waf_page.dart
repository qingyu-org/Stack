import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_waf_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_waf_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';
import 'baota_waf_lists_page.dart';
import 'baota_waf_list_page.dart';
import 'baota_waf_logs_page.dart';
import 'baota_waf_settings_page.dart';

/// 宝塔 Nginx 防火墙（btwaf）仪表盘。
///
/// 数据只来自插件已确认的 `get_config` / `get_total` / 日志接口；插件没有
/// 返回的指标显示为“—”，不把未知值画成 0 或伪造趋势。
class BaotaWafPage extends ConsumerStatefulWidget {
  const BaotaWafPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaWafPage> createState() => _BaotaWafPageState();
}

class _BaotaWafPageState extends ConsumerState<BaotaWafPage> {
  String? _busy;

  Future<void> _toggle(bool enabled) async {
    if (_busy != null) return;
    setState(() => _busy = 'toggle');
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaWafApi(BaotaApi(client)).setEnabled(enabled);
      if (!mounted) return;
      ref.invalidate(baotaWafProvider(widget.serverId));
      showAppSuccessToast(context.l10n.common_saved);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _refresh() {
    ref.invalidate(baotaWafProvider(widget.serverId));
    ref.invalidate(baotaWafTrendProvider(widget.serverId));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaWafProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_wafTitle,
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
          FrostedMenuItem(
            text: l10n.baota_wafSettingsTitle,
            icon: TablerIcons.settings,
            action: () => Navigator.of(context).push(
              CupertinoPageRoute<void>(
                builder: (_) => BaotaWafSettingsPage(serverId: widget.serverId),
              ),
            ),
          ),
          FrostedMenuItem(
            text: l10n.baota_wafAllLogs,
            icon: TablerIcons.list,
            action: () => _openLogs(context),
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            sliver: async.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 4,
                itemHeight: 100,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.alert_triangle,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (waf) {
                if (waf == null) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 48),
                      child: AppEmptyState(
                        icon: TablerIcons.shield_off,
                        title: l10n.baota_wafUnavailable,
                        subtitle: l10n.baota_wafUnavailableHint,
                      ),
                    ),
                  );
                }
                return SliverList.list(
                  children: [
                    _HeroCard(
                      waf: waf,
                      busy: _busy == 'toggle',
                      onToggle: _toggle,
                    ),
                    const SizedBox(height: 10),
                    _MetricGrid(waf: waf),
                    const SizedBox(height: 10),
                    _FeatureGrid(serverId: widget.serverId),
                    const SizedBox(height: 10),
                    _TrendCard(serverId: widget.serverId),
                    const SizedBox(height: 10),
                    _BreakdownCard(waf: waf),
                    const SizedBox(height: 10),
                    _TopIpCard(waf: waf),
                    const SizedBox(height: 10),
                    _LogCard(
                      logs: waf.logs.take(5).toList(growable: false),
                      onViewAll: () => _openLogs(context),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _openLogs(BuildContext context) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaWafLogsPage(serverId: widget.serverId),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.waf,
    required this.busy,
    required this.onToggle,
  });

  final BaotaWafOverview waf;
  final bool busy;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accent = waf.enabled
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : CupertinoColors.systemGrey.resolveFrom(context);
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(TablerIcons.shield_lock, size: 24, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.baota_wafTitle,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.label(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      waf.enabled ? l10n.baota_wafOn : l10n.baota_wafOff,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 51,
                height: 31,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Opacity(
                      opacity: busy ? 0.4 : 1,
                      child: AbsorbPointer(
                        absorbing: busy,
                        child: CupertinoSwitch(
                          value: waf.enabled,
                          onChanged: onToggle,
                        ),
                      ),
                    ),
                    if (busy) const CupertinoActivityIndicator(radius: 7),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(
                context,
              ).withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _HeroStat(
                    label: l10n.baota_wafAccumulated,
                    value: '${waf.totalBlocks}',
                  ),
                ),
                Container(
                  width: 0.5,
                  height: 26,
                  color: AppColors.separator(context).withValues(alpha: 0.2),
                ),
                Expanded(
                  child: _HeroStat(
                    label: l10n.baota_wafRuleHits,
                    value: '${waf.activeRules.length}',
                    alignEnd: true,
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

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.label(context),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.waf});

  final BaotaWafOverview waf;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cards = [
      _MetricCard(
        icon: TablerIcons.activity,
        label: l10n.baota_wafTodayRequests,
        value: waf.todayRequests?.toString(),
        accent: CupertinoColors.systemBlue,
      ),
      _MetricCard(
        icon: TablerIcons.bug,
        label: l10n.baota_wafMaliciousRequests,
        value: waf.maliciousRequests?.toString(),
        accent: CupertinoColors.systemRed,
      ),
      _MetricCard(
        icon: TablerIcons.shield_check,
        label: l10n.baota_wafIsolatedTrojan,
        value: waf.isolatedTrojan?.toString(),
        accent: CupertinoColors.systemOrange,
      ),
      _MetricCard(
        icon: TablerIcons.gauge,
        label: l10n.baota_wafRealtimeQps,
        value: waf.qps?.toStringAsFixed((waf.qps ?? 0) >= 10 ? 0 : 1),
        accent: CupertinoColors.systemTeal,
      ),
    ];
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          l10n.baota_wafPartialMetrics,
          style: TextStyle(
            fontSize: 10,
            color: AppColors.tertiaryLabel(context),
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String? value;
  final CupertinoDynamicColor accent;

  @override
  Widget build(BuildContext context) {
    final color = accent.resolveFrom(context);
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color.withValues(alpha: 0.9)),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value ?? '—',
            style: TextStyle(
              fontSize: 22,
              height: 1,
              fontWeight: FontWeight.w700,
              color: value == null
                  ? AppColors.tertiaryLabel(context)
                  : AppColors.label(context),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid({required this.serverId});

  final int serverId;

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final today = DateTime.now();
    String date(DateTime value) =>
        '${value.year}-${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
    final tiles = <_FeatureTile>[
      _FeatureTile(
        icon: TablerIcons.list,
        label: l10n.baota_wafAllLogs,
        onTap: () => _push(context, BaotaWafLogsPage(serverId: serverId)),
      ),
      _FeatureTile(
        icon: TablerIcons.shield_check,
        label: l10n.baota_wafSiteProtection,
        onTap: () => _push(
          context,
          BaotaWafReadOnlyListPage(
            serverId: serverId,
            title: l10n.baota_wafSiteProtection,
            method: 'get_site_config',
          ),
        ),
      ),
      _FeatureTile(
        icon: TablerIcons.list_check,
        label: l10n.baota_wafLists,
        onTap: () => _push(context, BaotaWafListsPage(serverId: serverId)),
      ),
      _FeatureTile(
        icon: TablerIcons.chart_bar,
        label: l10n.baota_wafReports,
        onTap: () => _push(
          context,
          BaotaWafReadOnlyListPage(
            serverId: serverId,
            title: l10n.baota_wafReports,
            method: 'get_report',
            params: {'start_time': date(today), 'end_time': date(today)},
          ),
        ),
      ),
      _FeatureTile(
        icon: TablerIcons.world,
        label: l10n.baota_wafRegion,
        onTap: () => _push(
          context,
          BaotaWafReadOnlyListPage(
            serverId: serverId,
            title: l10n.baota_wafRegion,
            route: '/btwaf/get_reg_tions.json',
          ),
        ),
      ),
      _FeatureTile(
        icon: TablerIcons.gauge,
        label: l10n.baota_wafTraffic,
        onTap: () => _push(
          context,
          BaotaWafReadOnlyListPage(
            serverId: serverId,
            title: l10n.baota_wafTraffic,
            route: '/btwaf/get_user_limit.json',
          ),
        ),
      ),
      _FeatureTile(
        icon: TablerIcons.wand,
        label: l10n.baota_wafCustomRules,
        onTap: () => _push(
          context,
          BaotaWafReadOnlyListPage(
            serverId: serverId,
            title: l10n.baota_wafCustomRules,
            method: 'get_customize_list',
          ),
        ),
      ),
      _FeatureTile(
        icon: TablerIcons.sparkles,
        label: l10n.baota_wafExclusiveRules,
        onTap: () => _push(
          context,
          BaotaWafReadOnlyListPage(
            serverId: serverId,
            title: l10n.baota_wafExclusiveRules,
            route: '/btwaf/get_cms_rule_list.json',
          ),
        ),
      ),
      _FeatureTile(
        icon: TablerIcons.settings,
        label: l10n.baota_wafGlobalSettings,
        onTap: () => _push(context, BaotaWafSettingsPage(serverId: serverId)),
      ),
    ];
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.baota_wafFeatures,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.label(context),
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tile in tiles)
                    SizedBox(
                      width: width,
                      child: _FeatureButton(tile: tile),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _FeatureTile {
  const _FeatureTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _FeatureButton extends StatelessWidget {
  const _FeatureButton({required this.tile});

  final _FeatureTile tile;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: tile.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.tertiaryBackground(context).withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(tile.icon, size: 16, color: AppColors.secondaryLabel(context)),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                tile.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.label(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendCard extends ConsumerWidget {
  const _TrendCard({required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(baotaWafTrendProvider(serverId));
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.baota_wafLast7Days,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.label(context),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 150,
            child: async.when(
              loading: () =>
                  const Center(child: CupertinoActivityIndicator(radius: 9)),
              error: (_, _) => _EmptyChart(label: l10n.baota_wafNoTrendData),
              data: (points) {
                final spots = <FlSpot>[
                  for (var i = 0; i < points.length; i++)
                    points[i].count == null
                        ? FlSpot.nullSpot
                        : FlSpot(i.toDouble(), points[i].count!.toDouble()),
                ];
                final available = spots
                    .where((spot) => spot != FlSpot.nullSpot)
                    .toList(growable: false);
                if (available.length < 2 ||
                    available.every((spot) => spot.y == 0)) {
                  return _EmptyChart(label: l10n.baota_wafNoTrendData);
                }
                return _LineTrend(points: points, spots: spots);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LineTrend extends StatelessWidget {
  const _LineTrend({required this.points, required this.spots});

  final List<BaotaWafTrendPoint> points;
  final List<FlSpot> spots;

  @override
  Widget build(BuildContext context) {
    final values = spots
        .where((spot) => spot != FlSpot.nullSpot)
        .map((spot) => spot.y);
    final maxY = math.max(
      1.0,
      (values.isEmpty ? 1.0 : values.reduce(math.max)) * 1.25,
    );
    final color = CupertinoColors.systemIndigo.resolveFrom(context);
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: math.max(1, points.length - 1).toDouble(),
        minY: 0,
        maxY: maxY,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: math.max(1, (maxY / 3).ceilToDouble()),
          getDrawingHorizontalLine: (_) => FlLine(
            color: AppColors.separator(context).withValues(alpha: 0.12),
            strokeWidth: 0.5,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 20,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final index = value.round();
                if (index < 0 || index >= points.length) {
                  return const SizedBox.shrink();
                }
                final day = points[index].date;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${day.month}/${day.day}',
                    style: TextStyle(
                      fontSize: 9,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) =>
                AppColors.secondaryBackground(context).withValues(alpha: 0.98),
            getTooltipItems: (items) => [
              for (final item in items)
                LineTooltipItem(
                  item.y.toStringAsFixed(0),
                  TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.25,
            color: color,
            barWidth: 2,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: 2.5,
                color: color,
                strokeWidth: 1,
                strokeColor: AppColors.background(context),
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0.22),
                  color.withValues(alpha: 0.01),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyChart extends StatelessWidget {
  const _EmptyChart({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        label,
        style: TextStyle(fontSize: 12, color: AppColors.tertiaryLabel(context)),
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.waf});

  final BaotaWafOverview waf;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rules = waf.activeRules.take(5).toList(growable: false);
    if (rules.isEmpty) {
      return PanelListCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Text(
          l10n.baota_wafNoRuleData,
          style: TextStyle(
            fontSize: 12,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      );
    }
    const palette = <CupertinoDynamicColor>[
      CupertinoColors.systemRed,
      CupertinoColors.systemOrange,
      CupertinoColors.systemYellow,
      CupertinoColors.systemTeal,
      CupertinoColors.systemIndigo,
    ];
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.baota_wafRules,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.label(context),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 118,
                height: 118,
                child: PieChart(
                  PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 30,
                    startDegreeOffset: -90,
                    sections: [
                      for (var i = 0; i < rules.length; i++)
                        PieChartSectionData(
                          value: rules[i].value.toDouble(),
                          color: palette[i].resolveFrom(context),
                          radius: 16,
                          showTitle: false,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    for (var i = 0; i < rules.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: palette[i].resolveFrom(context),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                rules[i].name.isEmpty
                                    ? rules[i].key
                                    : rules[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.secondaryLabel(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${rules[i].value}',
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
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopIpCard extends StatelessWidget {
  const _TopIpCard({required this.waf});

  final BaotaWafOverview waf;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final counts = <String, int>{};
    for (final log in waf.logs) {
      if (log.ip.isEmpty) continue;
      counts[log.ip] = (counts[log.ip] ?? 0) + 1;
    }
    final top = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final rows = top.take(5).toList(growable: false);
    if (rows.isEmpty) {
      return PanelListCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Text(
          l10n.baota_wafNoTopIps,
          style: TextStyle(
            fontSize: 12,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      );
    }
    final maxCount = rows.first.value.toDouble();
    final accent = CupertinoColors.systemOrange.resolveFrom(context);
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.baota_wafTopIpsRecent,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.label(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.baota_wafTopIpsSample(waf.logs.length),
            style: TextStyle(
              fontSize: 10,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < rows.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 108,
                    child: Text(
                      rows[i].key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Container(
                        height: 6,
                        color: AppColors.tertiaryBackground(
                          context,
                        ).withValues(alpha: 0.55),
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: rows[i].value / maxCount,
                          child: Container(color: accent),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 30,
                    child: Text(
                      '${rows[i].value}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.label(context),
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

class _LogCard extends StatelessWidget {
  const _LogCard({required this.logs, required this.onViewAll});

  final List<BaotaWafLog> logs;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (logs.isEmpty) {
      return PanelListCard(
        padding: const EdgeInsets.all(14),
        child: Text(
          l10n.baota_wafNoLogs,
          style: TextStyle(
            fontSize: 12,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      );
    }
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                l10n.baota_wafRecentLogs,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                ),
              ),
              const Spacer(),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                minimumSize: Size.zero,
                onPressed: onViewAll,
                child: Text(
                  l10n.baota_wafAllLogs,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final log in logs) _LogRow(log: log),
        ],
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.log});

  final BaotaWafLog log;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            TablerIcons.shield_x,
            size: 15,
            color: CupertinoColors.systemRed.resolveFrom(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.uri.isEmpty ? '—' : log.uri,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    log.time,
                    if (log.ip.isNotEmpty) log.ip,
                    if (log.location.isNotEmpty) log.location,
                    if (log.rule.isNotEmpty) log.rule,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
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
