import 'package:flutter/gestures.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/router/sheet_dismiss_refresh_mixin.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/frosted_refresh_control.dart';
import '../../../../data/dto/website/website_dto.dart';
import '../../../../domain/entities/panel_type.dart';
import '../../../../domain/entities/server.dart';
import '../../app_store/screens/app_store_page.dart';
import '../../server_detail/providers/active_server_provider.dart';
import '../../servers/providers/servers_provider.dart';
import '../providers/websites_provider.dart';
import '../widgets/website_list_item.dart';

enum _WebsiteFilter { all, running, stopped }

class WebsitesPage extends ConsumerStatefulWidget {
  const WebsitesPage({super.key, this.isActive = true});

  final bool isActive;

  @override
  ConsumerState<WebsitesPage> createState() => _WebsitesPageState();
}

class _WebsitesPageState extends ConsumerState<WebsitesPage>
    with SheetDismissRefreshMixin {
  final _scrollController = ScrollController();
  late final TapGestureRecognizer _appStoreRecognizer;
  _WebsiteFilter _filter = _WebsiteFilter.all;

  @override
  void onAllSheetsClosed() {
    if (widget.isActive) {
      ref.read(websitesControllerProvider.notifier).refresh();
    }
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _appStoreRecognizer = TapGestureRecognizer()
      ..onTap = () {
        final serverId = ref.read(activeServerIdProvider);
        Navigator.of(context).push(
          CupertinoPageRoute(builder: (_) => AppStorePage(serverId: serverId)),
        );
      };
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _appStoreRecognizer.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      ref.read(websitesControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(websitesControllerProvider);
    final activeServerId = ref.watch(activeServerIdProvider);
    final servers = ref.watch(serversNotifierProvider).valueOrNull;
    Server? activeServer;
    if (servers != null) {
      for (final server in servers) {
        if (server.id == activeServerId) {
          activeServer = server;
          break;
        }
      }
    }
    final panelName =
        activeServer?.resolvedPanelProductName ??
        (activeServer?.panelType == PanelType.baota ? '宝塔面板' : '1Panel');

    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        FrostedRefreshControl(
          onRefresh: () =>
              ref.read(websitesControllerProvider.notifier).refresh(),
          topSpacing: FrostedScaffold.contentTopPadding(context) + 8,
        ),
        asyncState.when(
          data: (state) {
            // OpenResty is not installed.
            if (state.isOpenRestyInstalled == false) {
              return SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.cube_box,
                        size: 48,
                        color: AppColors.tertiaryLabel(context),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        context.l10n.websites_openRestyNotInstalled,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      RichText(
                        textAlign: TextAlign.center,
                        text: TextSpan(
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.secondaryLabel(context),
                            fontFamily: '.AppleSystemUIFont',
                          ),
                          children: [
                            TextSpan(
                              text:
                                  context.l10n.websites_installOpenRestyPrefix,
                            ),
                            TextSpan(
                              text: context.l10n.websites_appStore,
                              style: TextStyle(
                                color: CupertinoColors.activeBlue.resolveFrom(
                                  context,
                                ),
                                fontWeight: FontWeight.w600,
                              ),
                              recognizer: _appStoreRecognizer,
                            ),
                            TextSpan(
                              text:
                                  context.l10n.websites_installOpenRestySuffix,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            // OpenResty is stopped.
            if (state.openRestyStatus == 'Stopped') {
              return SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.pause_circle,
                        size: 48,
                        color: AppColors.tertiaryLabel(context),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        context.l10n.websites_openRestyStopped,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.l10n.websites_startOpenRestyFromServiceMenu,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            if (state.websites.isEmpty) {
              return SliverFillRemaining(
                hasScrollBody: false,
                child: AppEmptyState(
                  icon: state.searchText.isEmpty
                      ? CupertinoIcons.globe
                      : CupertinoIcons.search,
                  title: state.searchText.isEmpty
                      ? context.l10n.websites_noWebsites
                      : context.l10n.websites_noMatchingWebsites,
                  subtitle: state.searchText.isEmpty
                      ? context.l10n.websites_createFirstWebsiteHint
                      : context.l10n.websites_tryAnotherKeyword,
                ),
              );
            }

            final filtered = _applyFilter(state.websites);
            final running = state.websites
                .where((item) => item.status.toLowerCase() == 'running')
                .length;
            final stopped = state.websites.length - running;

            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: _WebsitesSummaryBand(
                    total: state.websites.length,
                    running: running,
                    stopped: stopped,
                    filter: _filter,
                    onFilterChanged: (value) =>
                        setState(() => _filter = value),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppEmptyState(
                      icon: CupertinoIcons.line_horizontal_3_decrease,
                      title: _filter == _WebsiteFilter.running
                          ? context.l10n.websites_noMatchingWebsites
                          : context.l10n.websites_noWebsites,
                      subtitle: context.l10n.websites_tryAnotherKeyword,
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 132),
                    sliver: SliverList.builder(
                      itemCount:
                          filtered.length + (state.hasMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == filtered.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CupertinoActivityIndicator()),
                          );
                        }
                        final website = filtered[index];
                        return WebsiteListItem(
                          key: ValueKey('website-${website.id}'),
                          website: website,
                        );
                      },
                    ),
                  ),
              ],
            );
          },
          loading: () => SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 132),
            sliver: SliverList.list(
              children: List.generate(
                6,
                (index) => const WebsiteListItem(
                  website: WebsiteDto(
                    id: 0,
                    primaryDomain: '',
                    status: '',
                    type: '',
                    protocol: '',
                    expireDate: '',
                    sslExpireDate: '',
                    remark: '',
                    createdAt: '',
                    updatedAt: '',
                    siteDir: '',
                    sitePath: '',
                    runtimeName: '',
                    websiteRuntimeType: '',
                    dbID: 0,
                    dbType: '',
                  ),
                  loading: true,
                ),
              ),
            ),
          ),
          error: (err, _) => SliverFillRemaining(
            hasScrollBody: false,
            child: AppErrorState(
              title: context.l10n.websites_loadWebsitesFailedForPanel(
                panelName,
              ),
              error: err,
              onRetry: () =>
                  ref.read(websitesControllerProvider.notifier).refresh(),
            ),
          ),
        ),
      ],
    );
  }

  List<WebsiteDto> _applyFilter(List<WebsiteDto> websites) {
    return switch (_filter) {
      _WebsiteFilter.all => websites,
      _WebsiteFilter.running => websites
          .where((item) => item.status.toLowerCase() == 'running')
          .toList(growable: false),
      _WebsiteFilter.stopped => websites
          .where((item) => item.status.toLowerCase() != 'running')
          .toList(growable: false),
    };
  }
}

class _WebsitesSummaryBand extends StatelessWidget {
  const _WebsitesSummaryBand({
    required this.total,
    required this.running,
    required this.stopped,
    required this.filter,
    required this.onFilterChanged,
  });

  final int total;
  final int running;
  final int stopped;
  final _WebsiteFilter filter;
  final ValueChanged<_WebsiteFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: _FilterChip(
              label: l10n.websites_filterAll,
              count: total,
              selected: filter == _WebsiteFilter.all,
              color: AppColors.label(context),
              onTap: () => onFilterChanged(_WebsiteFilter.all),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _FilterChip(
              label: l10n.websites_filterRunning,
              count: running,
              selected: filter == _WebsiteFilter.running,
              color: CupertinoColors.systemGreen.resolveFrom(context),
              onTap: () => onFilterChanged(_WebsiteFilter.running),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _FilterChip(
              label: l10n.websites_filterStopped,
              count: stopped,
              selected: filter == _WebsiteFilter.stopped,
              color: CupertinoColors.systemGrey.resolveFrom(context),
              onTap: () => onFilterChanged(_WebsiteFilter.stopped),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.13)
              : AppColors.secondaryBackground(context).withValues(alpha: 0.52),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.28)
                : AppColors.separator(context).withValues(alpha: 0.12),
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? color : AppColors.secondaryLabel(context),
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? color : AppColors.tertiaryLabel(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
