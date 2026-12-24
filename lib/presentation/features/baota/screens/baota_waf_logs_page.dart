import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_plugin_api.dart'
    show baotaCleanInstallMessage;
import '../../../../data/dto/baota/baota_waf_dtos.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/skeleton_item.dart';
import '../providers/baota_providers.dart';

/// Nginx 防火墙拦截记录完整列表。
///
/// 概览页只展示最近 5 条；这里支持关键词搜索和分页加载，避免用户只能看到
/// 一屏“最近拦截”，看不到历史记录。
class BaotaWafLogsPage extends ConsumerStatefulWidget {
  const BaotaWafLogsPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaWafLogsPage> createState() => _BaotaWafLogsPageState();
}

class _BaotaWafLogsPageState extends ConsumerState<BaotaWafLogsPage> {
  static const _limit = 20;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  final List<BaotaWafLog> _logs = [];
  int _page = 1;
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  String? _pageError;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients ||
        _loading ||
        _loadingMore ||
        !_hasMore ||
        _pageError != null) {
      return;
    }
    if (_scroll.position.extentAfter < 360) _load(reset: false);
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load(reset: true);
    });
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _pageError = null;
        _page = 1;
        _hasMore = true;
        // 新搜索开始时不再展示旧结果，避免请求失败时旧列表被误认为
        // 新查询的结果。
        _logs.clear();
        _total = 0;
      });
    } else {
      if (_loading || _loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    }

    final requestId = ++_requestId;
    final page = reset ? 1 : _page + 1;
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      final result = await repo.listWafLogs(
        page: page,
        limit: _limit,
        keyword: _search.text.trim(),
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        if (reset) _logs.clear();
        _logs.addAll(result.logs);
        _page = page;
        _total = result.total;
        _hasMore = result.hasMore;
        _loading = false;
        _loadingMore = false;
        _pageError = null;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      if (!reset && _logs.isNotEmpty) {
        setState(() {
          _loadingMore = false;
          _pageError = '$error';
        });
        return;
      }
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = baotaCleanInstallMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_wafAllLogs,
      body: CustomScrollView(
        controller: _scroll,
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
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            sliver: SliverToBoxAdapter(
              child: CupertinoSearchTextField(
                controller: _search,
                placeholder: l10n.baota_wafSearchHint,
                onChanged: _onSearchChanged,
                onSubmitted: (_) => _load(reset: true),
                style: TextStyle(fontSize: 14, color: AppColors.label(context)),
                backgroundColor: AppColors.secondaryBackground(
                  context,
                ).withValues(alpha: 0.6),
              ),
            ),
          ),
          if (_loading)
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 32),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    SkeletonItem(
                      width: double.infinity,
                      height: 92,
                      borderRadius: 14,
                    ),
                    SizedBox(height: 10),
                    SkeletonItem(
                      width: double.infinity,
                      height: 92,
                      borderRadius: 14,
                    ),
                  ],
                ),
              ),
            )
          else if (_error != null && _logs.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 64),
                child: AppEmptyState(
                  icon: TablerIcons.alert_triangle,
                  title: l10n.baota_loadFailed,
                  subtitle: _error,
                  actionLabel: l10n.common_retry,
                  onAction: () => _load(reset: true),
                ),
              ),
            )
          else if (_logs.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 64),
                child: AppEmptyState(
                  icon: TablerIcons.shield_check,
                  title: l10n.baota_wafNoLogs,
                  subtitle: _search.text.trim().isEmpty
                      ? null
                      : l10n.baota_wafNoSearchResults,
                ),
              ),
            )
          else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
              sliver: SliverToBoxAdapter(
                child: Text(
                  l10n.baota_wafLogCount(_total),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              sliver: SliverList.list(
                children: [for (final log in _logs) _WafLogCard(log: log)],
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                child: _pageError != null
                    ? Column(
                        children: [
                          Text(
                            l10n.common_loadingFailed,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.tertiaryLabel(context),
                            ),
                          ),
                          const SizedBox(height: 5),
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            minimumSize: Size.zero,
                            onPressed: () {
                              setState(() => _pageError = null);
                              _load(reset: false);
                            },
                            child: Text(
                              l10n.common_retry,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      )
                    : _hasMore
                    ? CupertinoButton(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        minimumSize: Size.zero,
                        color: AppColors.secondaryBackground(
                          context,
                        ).withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                        onPressed: _loadingMore
                            ? null
                            : () => _load(reset: false),
                        child: _loadingMore
                            ? const CupertinoActivityIndicator(radius: 8)
                            : Text(
                                l10n.baota_wafLoadMore,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.secondaryLabel(context),
                                ),
                              ),
                      )
                    : Text(
                        l10n.baota_wafAllLoaded(_logs.length),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WafLogCard extends StatefulWidget {
  const _WafLogCard({required this.log});

  final BaotaWafLog log;

  @override
  State<_WafLogCard> createState() => _WafLogCardState();
}

class _WafLogCardState extends State<_WafLogCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final log = widget.log;
    final risk = log.risk.isNotEmpty ? log.risk : log.rule;
    return PanelListCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.zero,
      onTap: () => setState(() => _expanded = !_expanded),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: CupertinoColors.systemRed
                        .resolveFrom(context)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    log.method.isEmpty ? 'HTTP' : log.method.toUpperCase(),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: CupertinoColors.systemRed.resolveFrom(context),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    log.uri.isEmpty ? '—' : log.uri,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (log.statusCode != null)
                  Text(
                    '${log.statusCode}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Icon(
                    CupertinoIcons.chevron_down,
                    size: 13,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              [
                log.time,
                if (log.ip.isNotEmpty) log.ip,
                if (log.location.isNotEmpty) log.location,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
            if (risk.isNotEmpty || log.serverName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (log.serverName.isNotEmpty) log.serverName,
                  if (risk.isNotEmpty) risk,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: CupertinoColors.systemOrange.resolveFrom(context),
                ),
              ),
            ],
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: !_expanded
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (log.userAgent.isNotEmpty)
                            _DetailLine(
                              label: 'User-Agent',
                              value: log.userAgent,
                            ),
                          if (log.incomingValue.isNotEmpty)
                            _DetailLine(
                              label: l10n.baota_wafMatchedValue,
                              value: log.incomingValue,
                            ),
                          if (log.blockade.isNotEmpty)
                            _DetailLine(
                              label: l10n.baota_wafBlockade,
                              value: log.blockade,
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.35,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
