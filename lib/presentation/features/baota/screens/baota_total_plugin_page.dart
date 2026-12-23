import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format_utils.dart';
import '../../../../data/api/baota/baota_total_api.dart';
import '../../../../data/dto/baota/baota_total_dtos.dart';
import '../../../../data/api/baota_api.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_plugin_feature_providers.dart';
import '../widgets/baota_plugin_widgets.dart';

/// 宝塔网站监控报表（`total` 插件）概览页。
class BaotaTotalPluginPage extends ConsumerStatefulWidget {
  const BaotaTotalPluginPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaTotalPluginPage> createState() =>
      _BaotaTotalPluginPageState();
}

class _BaotaTotalPluginPageState extends ConsumerState<BaotaTotalPluginPage> {
  String? _busy;

  Future<BaotaTotalApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaTotalApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(baotaTotalOverviewProvider(widget.serverId));
  }

  Future<void> _run(
    String busyKey,
    Future<void> Function(BaotaTotalApi api) action,
  ) async {
    if (_busy != null) return;
    setState(() => _busy = busyKey);
    try {
      await action(await _api());
      if (!mounted) return;
      _refresh();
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

  Future<void> _toggleGlobal(bool enabled) {
    return _run('global', (api) => api.setEnabled(enabled));
  }

  Future<void> _toggleSite(BaotaTotalSite site, bool enabled) {
    return _run(
      'site:${site.name}',
      (api) => api.setSiteEnabled(site.name, enabled),
    );
  }

  void _openSite(BaotaTotalSite site) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaTotalSitePage(
          serverId: widget.serverId,
          siteName: site.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaTotalOverviewProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_totalTitle,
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
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (overview) => SliverList.list(
                children: [
                  _OverviewCard(
                    overview: overview,
                    busy: _busy == 'global',
                    onToggle: _busy == null ? _toggleGlobal : null,
                  ),
                  const SizedBox(height: 8),
                  BaotaPluginMetricGrid(
                    metrics: [
                      BaotaPluginMetric(l10n.baota_totalPv, '${overview.totalPv}'),
                      BaotaPluginMetric(l10n.baota_totalUv, '${overview.totalUv}'),
                      BaotaPluginMetric(l10n.baota_totalIp, '${overview.totalIp}'),
                      BaotaPluginMetric(
                        l10n.baota_totalTraffic,
                        formatBytes(overview.totalNetwork),
                      ),
                      BaotaPluginMetric(
                        l10n.baota_totalRequest,
                        '${overview.totalRequest}',
                      ),
                    ],
                  ),
                  BaotaPluginSectionTitle(text: l10n.baota_totalSites),
                  if (overview.sites.isEmpty)
                    PanelListCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          l10n.baota_totalNoSites,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    )
                  else
                    for (final site in overview.sites)
                      _SiteCard(
                        site: site,
                        busy: _busy == 'site:${site.name}',
                        enabled: _busy == null,
                        onToggle: _toggleSite,
                        onOpen: () => _openSite(site),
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

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.overview,
    required this.busy,
    required this.onToggle,
  });

  final BaotaTotalOverview overview;
  final bool busy;
  final ValueChanged<bool>? onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: CupertinoColors.systemTeal.resolveFrom(
                context,
              ).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              TablerIcons.chart_line,
              size: 19,
              color: CupertinoColors.systemTeal.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_totalMonitoring,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  overview.enabled ? l10n.baota_pluginEnabled : l10n.baota_pluginDisabled,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            CupertinoSwitch(
              value: overview.enabled,
              onChanged: onToggle,
            ),
        ],
      ),
    );
  }
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({
    required this.site,
    required this.busy,
    required this.enabled,
    required this.onToggle,
    required this.onOpen,
  });

  final BaotaTotalSite site;
  final bool busy;
  final bool enabled;
  final Future<void> Function(BaotaTotalSite site, bool enabled) onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  site.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(
                label: site.enabled ? l10n.baota_wafOn : l10n.baota_wafOff,
                active: site.enabled,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${l10n.baota_totalPv} ${site.dayPv}  ·  '
            '${l10n.baota_totalUv} ${site.dayUv}  ·  '
            '${l10n.baota_totalIp} ${site.dayIp}  ·  '
            '${formatBytes(site.dayNetwork)}  ·  '
            '${l10n.baota_totalRequest} ${site.dayRequest}  ·  '
            '${l10n.baota_totalSpider} ${site.daySpider}',
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l10n.baota_totalTotal} ${formatBytes(site.network)} · '
                  '${l10n.baota_totalRequest} ${site.request}',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ),
              if (busy)
                const CupertinoActivityIndicator(radius: 8)
              else
                CupertinoSwitch(
                  value: site.enabled,
                  onChanged: enabled
                      ? (value) {
                          onToggle(site, value);
                        }
                      : null,
                ),
              Icon(
                TablerIcons.chevron_right,
                size: 17,
                color: AppColors.tertiaryLabel(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 单站点监控详情：今日/昨日概览、流量日报、蜘蛛统计与访问地区。
class BaotaTotalSitePage extends ConsumerStatefulWidget {
  const BaotaTotalSitePage({
    super.key,
    required this.serverId,
    required this.siteName,
  });

  final int serverId;
  final String siteName;

  @override
  ConsumerState<BaotaTotalSitePage> createState() => _BaotaTotalSitePageState();
}

class _BaotaTotalSitePageState extends ConsumerState<BaotaTotalSitePage> {
  String _day = '';

  static String _dateForOffset(int offsetDays) {
    final date = DateTime.now().subtract(Duration(days: offsetDays));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  void _refresh() {
    ref.invalidate(
      baotaTotalSiteDetailProvider((
        serverId: widget.serverId,
        siteName: widget.siteName,
        day: _day,
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final yesterday = _dateForOffset(1);
    final async = ref.watch(
      baotaTotalSiteDetailProvider((
        serverId: widget.serverId,
        siteName: widget.siteName,
        day: _day,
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
            sliver: SliverList.list(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.siteName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 168,
                      child: CupertinoSlidingSegmentedControl<String>(
                        groupValue: _day,
                        children: {
                          '': Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(l10n.baota_totalToday),
                          ),
                          yesterday: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(l10n.baota_totalYesterday),
                          ),
                        },
                        onValueChanged: (value) {
                          if (value == null) return;
                          setState(() => _day = value);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                async.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: CupertinoActivityIndicator()),
                  ),
                  error: (error, _) => Padding(
                    padding: const EdgeInsets.only(top: 32),
                    child: AppEmptyState(
                      icon: TablerIcons.chart_bar_off,
                      title: l10n.baota_loadFailed,
                      subtitle: '$error',
                      actionLabel: l10n.common_retry,
                      onAction: _refresh,
                    ),
                  ),
                  data: (detail) => _SiteDetailBody(
                    detail: detail,
                    dayLabel: _day.isEmpty ? l10n.baota_totalToday : l10n.baota_totalYesterday,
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

class _SiteDetailBody extends StatelessWidget {
  const _SiteDetailBody({required this.detail, required this.dayLabel});

  final BaotaTotalSiteDetail detail;
  final String dayLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final summary = detail.summary;
    final errors = summary.day500 + summary.day502 + summary.day503;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BaotaPluginSectionTitle(
          text: '${l10n.baota_totalOverview} · $dayLabel',
        ),
        BaotaPluginMetricGrid(
          metrics: [
            BaotaPluginMetric(l10n.baota_totalPv, '${summary.dayPv}'),
            BaotaPluginMetric(l10n.baota_totalUv, '${summary.dayUv}'),
            BaotaPluginMetric(l10n.baota_totalIp, '${summary.dayIp}'),
            BaotaPluginMetric(
              l10n.baota_totalTraffic,
              formatBytes(summary.dayNetwork),
            ),
            BaotaPluginMetric(
              l10n.baota_totalRequest,
              '${summary.dayRequest}',
            ),
            BaotaPluginMetric('POST', '${summary.dayPost}'),
            BaotaPluginMetric('GET', '${summary.dayGet}'),
            BaotaPluginMetric(l10n.baota_totalError5xx, '$errors'),
          ],
        ),
        BaotaPluginSectionTitle(text: l10n.baota_totalTraffic),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: detail.traffic.days.isEmpty
              ? _EmptyLine(text: l10n.baota_totalNoTraffic)
              : Column(
                  children: [
                    _TableHeader(
                      cells: [
                        l10n.baota_totalDate,
                        l10n.baota_totalTraffic,
                        l10n.baota_totalPv,
                        l10n.baota_totalUv,
                        l10n.baota_totalRequest,
                      ],
                    ),
                    for (final day in detail.traffic.days.take(30))
                      _TableRow(
                        cells: [
                          day.date,
                          formatBytes(day.size),
                          '${day.pv}',
                          '${day.uv}',
                          '${day.request}',
                        ],
                      ),
                  ],
                ),
        ),
        BaotaPluginSectionTitle(text: l10n.baota_totalSpiders),
        BaotaPluginMetricGrid(
          metrics: [
            BaotaPluginMetric(l10n.baota_totalToday, '${detail.spiders.totalDay}'),
            BaotaPluginMetric(l10n.baota_totalTotal, '${detail.spiders.totalAll}'),
          ],
        ),
        const SizedBox(height: 8),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: detail.spiders.days.isEmpty
              ? _EmptyLine(text: l10n.baota_totalNoSpiders)
              : Column(
                  children: [
                    _TableHeader(
                      cells: [
                        l10n.baota_totalDate,
                        l10n.baota_totalBaidu,
                        l10n.baota_totalGoogle,
                        l10n.baota_totalOther,
                        l10n.baota_totalTotal,
                      ],
                    ),
                    for (final day in detail.spiders.days.take(30))
                      _TableRow(
                        cells: [
                          day.date,
                          '${day.baidu}',
                          '${day.google}',
                          '${day.other}',
                          '${day.total}',
                        ],
                      ),
                  ],
                ),
        ),
        BaotaPluginSectionTitle(text: l10n.baota_totalRegions),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: detail.regions.isEmpty
              ? _EmptyLine(text: l10n.baota_totalNoRegions)
              : Column(
                  children: [
                    _TableHeader(
                      cells: [
                        l10n.baota_totalRegion,
                        l10n.baota_totalPv,
                        l10n.baota_totalRatio,
                      ],
                    ),
                    for (final region in detail.regions)
                      _TableRow(
                        cells: [
                          region.area,
                          '${region.count}',
                          region.percentage.isEmpty
                              ? '-'
                              : '${region.percentage}%',
                        ],
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader({required this.cells});

  final List<String> cells;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: i == 0 ? 3 : 2,
              child: Text(
                cells[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.tertiaryLabel(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({required this.cells});

  final List<String> cells;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: i == 0 ? 3 : 2,
              child: Text(
                cells[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.label(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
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
