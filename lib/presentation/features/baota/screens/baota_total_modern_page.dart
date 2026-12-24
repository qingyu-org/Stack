import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format_utils.dart';
import '../../../../data/dto/baota/baota_total_modern_dtos.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_plugin_feature_providers.dart';
import '../widgets/baota_plugin_widgets.dart';

/// 网站监控报表（`monitor` 插件）概览页。
///
/// 数据来自插件自己的 `/monitor/*.json` 与 `/project/monitor/get_overview`
/// 路由，见 [BaotaTotalModernApi]。
class BaotaTotalModernPage extends ConsumerStatefulWidget {
  const BaotaTotalModernPage({
    super.key,
    required this.serverId,
    required this.pluginName,
    required this.version,
  });

  final int serverId;
  final String pluginName;
  final String version;

  @override
  ConsumerState<BaotaTotalModernPage> createState() =>
      _BaotaTotalModernPageState();
}

class _BaotaTotalModernPageState extends ConsumerState<BaotaTotalModernPage> {
  void _refresh() {
    ref.invalidate(baotaTotalModernSitesProvider(widget.serverId));
    ref.invalidate(baotaTotalModernOverviewProvider(widget.serverId));
  }

  void _openSite(BaotaTotalModernSite site) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) =>
            BaotaTotalModernSitePage(serverId: widget.serverId, site: site),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final overview = ref.watch(
      baotaTotalModernOverviewProvider(widget.serverId),
    );
    final sites = ref.watch(baotaTotalModernSitesProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_pluginSiteMonitor,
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
            sliver: overview.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 4,
                itemHeight: 84,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.chart_bar_off,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (data) => SliverList.list(
                children: [
                  _VersionCard(
                    version: widget.version,
                    pluginName: widget.pluginName,
                    todayDate: data.todayDate,
                  ),
                  BaotaPluginSectionTitle(text: l10n.baota_totalOverview),
                  _TodayMetricGrid(overview: data),
                  if (data.trend.isNotEmpty) ...[
                    BaotaPluginSectionTitle(text: l10n.baota_totalTrend7Days),
                    _TrendChartCard(points: data.trend),
                  ],
                  BaotaPluginSectionTitle(text: l10n.baota_totalTopSites),
                  BaotaPluginPanel(
                    padding: const EdgeInsets.fromLTRB(14, 4, 12, 4),
                    child: data.topSites.isEmpty
                        ? _EmptyLine(text: l10n.baota_totalNoSites)
                        : _TopSites(
                            items: data.topSites,
                            onTap: (item) => _openNamedSite(item.site),
                          ),
                  ),
                  if (data.trend.isNotEmpty) ...[
                    BaotaPluginSectionTitle(text: l10n.baota_totalDaily),
                    BaotaPluginDailyTable(
                      days: [
                        for (final point in data.trend.reversed)
                          BaotaPluginDailyRow(
                            date: point.date,
                            metrics: point.metrics,
                          ),
                      ],
                    ),
                  ],
                  BaotaPluginSectionTitle(text: l10n.baota_totalSites),
                  ...switch (sites) {
                    AsyncData(:final value) => [
                      if (value.isEmpty)
                        BaotaPluginPanel(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          child: _EmptyLine(text: l10n.baota_totalNoSites),
                        )
                      else
                        for (final site in value)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _SiteRowCard(
                              name: site.name,
                              remark: site.remark,
                              onTap: () => _openSite(site),
                            ),
                          ),
                    ],
                    AsyncError() => [
                      BaotaPluginPanel(
                        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.baota_totalSitesFailed,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.secondaryLabel(context),
                                ),
                              ),
                            ),
                            BaotaPluginActionButton(
                              label: l10n.common_retry,
                              onTap: _refresh,
                            ),
                          ],
                        ),
                      ),
                    ],
                    _ => [
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CupertinoActivityIndicator()),
                      ),
                    ],
                  },
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 热门站点里点到某个域名时，按站点名在站点列表里找对应站点，再打开详情。
  void _openNamedSite(String name) {
    final sites = ref
        .read(baotaTotalModernSitesProvider(widget.serverId))
        .valueOrNull;
    if (sites == null) return;
    final target = name.trim().toLowerCase();
    for (final site in sites) {
      if (site.name.toLowerCase() == target) {
        _openSite(site);
        return;
      }
    }
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.version,
    required this.pluginName,
    required this.todayDate,
  });

  final String version;
  final String pluginName;
  final String todayDate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final teal = BaotaPluginPalette.acceptor(context);
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      backgroundAlpha: 0.72,
      borderRadius: 18,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [teal, CupertinoColors.systemCyan.resolveFrom(context)],
              ),
              borderRadius: BorderRadius.circular(13),
              boxShadow: [
                BoxShadow(
                  color: teal.withValues(alpha: 0.28),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              TablerIcons.device_analytics,
              size: 21,
              color: CupertinoColors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_totalMonitoring,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    pluginName,
                    if (version.isNotEmpty) 'v$version',
                    if (todayDate.isNotEmpty) todayDate,
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(
            label: l10n.baota_pluginEnabled,
            active: true,
            activeColor: teal,
          ),
        ],
      ),
    );
  }
}

/// 今日五个主指标 + 环比。
class _TodayMetricGrid extends StatelessWidget {
  const _TodayMetricGrid({required this.overview});

  final BaotaTotalModernOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final today = overview.today;
    return BaotaPluginMetricGrid(
      accent: BaotaPluginPalette.acceptor(context),
      metrics: [
        BaotaPluginMetric(
          l10n.baota_totalPv,
          baotaFormatCount(today.pv),
          compare: overview.compare['pv'],
        ),
        BaotaPluginMetric(
          l10n.baota_totalUv,
          baotaFormatCount(today.uv),
          compare: overview.compare['uv'],
        ),
        BaotaPluginMetric(
          l10n.baota_totalIp,
          baotaFormatCount(today.ipCount),
          compare: overview.compare['ip_count'],
        ),
        BaotaPluginMetric(
          l10n.baota_totalRequest,
          baotaFormatCount(today.request),
          compare: overview.compare['req_count'],
        ),
        BaotaPluginMetric(
          l10n.baota_totalTraffic,
          formatBytes(today.bytes),
          compare: overview.compare['traffic'],
        ),
        BaotaPluginMetric(
          l10n.baota_totalSpider,
          baotaFormatCount(today.spiderCount),
        ),
      ],
    );
  }
}

/// 热门站点：排名徽标 + 域名 + 请求量对比条。
class _TopSites extends StatelessWidget {
  const _TopSites({required this.items, required this.onTap});

  final List<BaotaTotalModernSiteRank> items;
  final ValueChanged<BaotaTotalModernSiteRank> onTap;

  @override
  Widget build(BuildContext context) {
    final peak = items.fold<int>(
      0,
      (max, item) => math.max(max, item.metrics.request),
    );
    final colors = [
      BaotaPluginPalette.acceptor(context),
      BaotaPluginPalette.visitor(context),
      BaotaPluginPalette.network(context),
      BaotaPluginPalette.warning(context),
      CupertinoColors.systemPink.resolveFrom(context),
    ];
    return Column(
      children: [
        for (var i = 0; i < items.length; i++)
          _TopSiteTile(
            rank: i + 1,
            item: items[i],
            ratio: peak == 0 ? 0 : items[i].metrics.request / peak,
            color: colors[i % colors.length],
            onTap: () => onTap(items[i]),
            last: i == items.length - 1,
          ),
      ],
    );
  }
}

class _TopSiteTile extends StatelessWidget {
  const _TopSiteTile({
    required this.rank,
    required this.item,
    required this.ratio,
    required this.color,
    required this.onTap,
    required this.last,
  });

  final int rank;
  final BaotaTotalModernSiteRank item;
  final double ratio;
  final Color color;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '$rank',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        item.site,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      baotaFormatCount(item.metrics.request),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.label(context),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      l10n.baota_totalRequest,
                      style: TextStyle(
                        fontSize: 10,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ),
                    Icon(
                      TablerIcons.chevron_right,
                      size: 15,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Padding(
                  padding: const EdgeInsets.only(left: 29),
                  child: Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: Stack(
                            children: [
                              Container(
                                height: 5,
                                color: AppColors.tertiaryBackground(context),
                              ),
                              FractionallySizedBox(
                                widthFactor: ratio.clamp(0.02, 1.0).toDouble(),
                                child: Container(
                                  height: 5,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        color.withValues(alpha: 0.5),
                                        color,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        formatBytes(item.metrics.bytes),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.secondaryLabel(context),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!last)
            Container(
              height: 0.5,
              margin: const EdgeInsets.only(left: 29),
              color: AppColors.separator(context).withValues(alpha: 0.16),
            ),
        ],
      ),
    );
  }
}

/// 近 7 天 PV 的迷你柱状图：柱子高度即当天 PV 的相对大小。
class _TrendChartCard extends StatelessWidget {
  const _TrendChartCard({required this.points});

  final List<BaotaTotalModernTrendPoint> points;

  static String _shortDate(String date) {
    final parts = date.split('-');
    if (parts.length >= 3) {
      final month = int.tryParse(parts[1]) ?? parts[1];
      final day = int.tryParse(parts[2]) ?? parts[2];
      return '$month/$day';
    }
    return date;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final teal = BaotaPluginPalette.acceptor(context);
    final peak = points.fold<int>(
      0,
      (max, point) => math.max(max, point.metrics.pv),
    );
    final total = points.fold<int>(0, (sum, p) => sum + p.metrics.pv);
    return BaotaPluginPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                baotaFormatCount(total),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 5),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '${l10n.baota_totalPv} · ${l10n.baota_totalTotal}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < points.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final pv = points[i].metrics.pv;
                                final factor = peak == 0 ? 0.0 : pv / peak;
                                final height = math.max(
                                  pv == 0 ? 3.0 : 6.0,
                                  constraints.maxHeight * factor,
                                );
                                final latest = i == points.length - 1;
                                return Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    height: height,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                        colors: [
                                          teal.withValues(
                                            alpha: latest ? 1 : 0.75,
                                          ),
                                          teal.withValues(
                                            alpha: latest ? 0.55 : 0.28,
                                          ),
                                        ],
                                      ),
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(5),
                                        bottom: Radius.circular(2),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _shortDate(points[i].date),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: AppColors.tertiaryLabel(context),
                              fontWeight: i == points.length - 1
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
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

/// 站点列表里的一行：首字母色块 + 站点名 + 备注 + 箭头。
class _SiteRowCard extends StatelessWidget {
  const _SiteRowCard({
    required this.name,
    required this.remark,
    required this.onTap,
  });

  final String name;
  final String remark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initials = trimmed.isEmpty
        ? '?'
        : trimmed.substring(0, 1).toUpperCase();
    final color = BaotaPluginPalette.of(context, name.hashCode.abs());
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
      borderRadius: 16,
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              initials,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                if (remark.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      remark,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Icon(
            TablerIcons.chevron_right,
            size: 17,
            color: AppColors.tertiaryLabel(context),
          ),
        ],
      ),
    );
  }
}

/// 站点详情页顶部：域名 + 首字母色块。
class _SiteHeader extends StatelessWidget {
  const _SiteHeader({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initials = trimmed.isEmpty
        ? '?'
        : trimmed.substring(0, 1).toUpperCase();
    final color = BaotaPluginPalette.of(context, name.hashCode.abs());
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(alpha: 0.9),
                  color.withValues(alpha: 0.6),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(
                CupertinoColors.white,
                BlendMode.srcIn,
              ),
              child: Text(
                initials,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.label(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 单站点详情：实时数据、近十分钟活跃、近 30 天日报。
class BaotaTotalModernSitePage extends ConsumerWidget {
  const BaotaTotalModernSitePage({
    super.key,
    required this.serverId,
    required this.site,
  });

  final int serverId;
  final BaotaTotalModernSite site;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(
      baotaTotalModernSiteDetailProvider((
        serverId: serverId,
        siteName: site.name,
      )),
    );
    void refresh() => ref.invalidate(
      baotaTotalModernSiteDetailProvider((
        serverId: serverId,
        siteName: site.name,
      )),
    );

    return FrostedScaffold(
      title: l10n.baota_totalSiteDetail,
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
                itemHeight: 84,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.chart_bar_off,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: refresh,
                  ),
                ),
              ),
              data: (detail) => SliverList.list(
                children: [
                  _SiteHeader(name: site.name),
                  BaotaPluginSectionTitle(text: l10n.baota_totalRealtime),
                  BaotaPluginMetricGrid(
                    accent: BaotaPluginPalette.visitor(context),
                    metrics: [
                      BaotaPluginMetric(
                        l10n.baota_totalTotalRequest,
                        baotaFormatCount(detail.realtime.totalRequest),
                      ),
                      BaotaPluginMetric(
                        l10n.baota_totalTraffic,
                        formatBytes(detail.realtime.totalBytes),
                      ),
                      BaotaPluginMetric(
                        l10n.baota_totalAvgTake,
                        '${detail.realtime.avgTake} ms',
                      ),
                      BaotaPluginMetric(
                        l10n.baota_totalActive10Min,
                        baotaFormatCount(detail.tenMinute.total),
                      ),
                      BaotaPluginMetric(
                        l10n.baota_totalNowPv,
                        baotaFormatCount(detail.realtime.nowPv),
                      ),
                      BaotaPluginMetric(
                        l10n.baota_totalNowUv,
                        baotaFormatCount(detail.realtime.nowUv),
                      ),
                      BaotaPluginMetric(
                        l10n.baota_totalNowIp,
                        baotaFormatCount(detail.realtime.nowIp),
                      ),
                      BaotaPluginMetric(
                        l10n.baota_totalNowRequest,
                        baotaFormatCount(detail.realtime.nowRequest),
                      ),
                    ],
                  ),
                  BaotaPluginSectionTitle(text: l10n.baota_totalDaily30),
                  BaotaPluginDailyTable(
                    emptyText: l10n.baota_totalNoTraffic,
                    days: [
                      for (final day in detail.daily.reversed)
                        BaotaPluginDailyRow(
                          date: day.date,
                          metrics: day.metrics,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.secondaryLabel(context),
        ),
      ),
    );
  }
}
