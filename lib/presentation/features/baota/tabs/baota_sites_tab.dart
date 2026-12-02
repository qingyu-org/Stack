import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/panel_filter_chips.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/panel_site_card.dart';
import '../../../common/components/status_pill.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/app_action_components.dart';
import '../../../common/components/action_sheet_info_card.dart';
import '../../../../data/dto/website/website_detail_dto.dart';
import '../../../common/file/panel_file_source.dart';
import '../../../common/file/panel_files_labels.dart';
import '../../../common/file/panel_files_page.dart';
import '../../server_detail/providers/active_server_provider.dart';
import '../../websites/providers/website_detail_provider.dart';
import '../../websites/widgets/website_domain_sheet.dart';
import '../../websites/widgets/website_https_sheet.dart';
import '../../websites/widgets/website_log_sheet.dart';
import '../providers/baota_providers.dart';
import '../screens/baota_site_settings_page.dart';
import '../widgets/baota_state_views.dart';

class BaotaSitesTab extends ConsumerStatefulWidget {
  const BaotaSitesTab({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaSitesTab> createState() => _BaotaSitesTabState();
}

enum _SiteFilter { all, running, stopped }

class _BaotaSitesTabState extends ConsumerState<BaotaSitesTab> {
  final Set<String> _busy = {};
  _SiteFilter _filter = _SiteFilter.all;

  List<BaotaSite> _applyFilter(List<BaotaSite> sites) {
    return switch (_filter) {
      _SiteFilter.all => sites,
      _SiteFilter.running =>
        sites.where((site) => site.isRunning == true).toList(growable: false),
      _SiteFilter.stopped =>
        sites.where((site) => site.isRunning == false).toList(growable: false),
    };
  }

  Future<void> _refresh() async {
    ref.invalidate(baotaSitesProvider(widget.serverId));
    await ref.read(baotaSitesProvider(widget.serverId).future);
  }

  Future<void> _toggle(BaotaSite site, bool running) async {
    if (site.isRunning == null) return;
    final l10n = context.l10n;
    final key = site.id.isNotEmpty ? site.id : site.name;
    setState(() => _busy.add(key));
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.setSiteRunning(site, !running);
      if (!mounted) return;
      showAppSuccessToast(
        running ? l10n.baota_siteStopped : l10n.baota_siteStarted,
      );
      ref.invalidate(baotaSitesProvider(widget.serverId));
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _confirmDelete(BaotaSite site) async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_deleteSiteTitle,
      content: l10n.baota_deleteSiteMessage(site.name),
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _delete(site);
  }

  Future<void> _delete(BaotaSite site) async {
    final l10n = context.l10n;
    final key = site.id.isNotEmpty ? site.id : site.name;
    setState(() => _busy.add(key));
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.deleteSite(site);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_siteDeleted);
      ref.invalidate(baotaSitesProvider(widget.serverId));
      ref.invalidate(baotaOverviewProvider(widget.serverId));
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _openUrl(BaotaSite site) async {
    final uri = _siteUri(site.name);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      showAppErrorToast(context.l10n.baota_siteOpenFailed);
    }
  }

  /// 站点名通常是域名；只有看起来像域名/IP 时才允许打开浏览器。
  static Uri? _siteUri(String name) {
    final value = name.trim();
    if (value.isEmpty) return null;
    final uri = value.contains('://')
        ? Uri.tryParse(value)
        : Uri.tryParse('http://$value');
    final host = uri?.host ?? '';
    if (host.isEmpty) return null;
    if (host == 'localhost' ||
        host.contains('.') ||
        _ipPattern.hasMatch(host)) {
      return uri;
    }
    return null;
  }

  static final _ipPattern = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

  void _showActions(BaotaSite site) {
    final l10n = context.l10n;
    showActionSheet<void>(
      context: context,
      builder: (sheetContext) => ActionSheetScaffold(
        isAdaptive: true,
        showHandle: false,
        isFloating: true,
        infoCard: _SiteInfoCard(site: site),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppActionGroup(
              children: [
                AppActionRow(
                  icon: TablerIcons.settings,
                  iconColor: CupertinoColors.activeBlue,
                  title: l10n.baota_siteManage,
                  subtitle: Text(l10n.baota_siteManageSubtitle),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openSiteManagement(site);
                  },
                ),
                AppActionRow(
                  icon: TablerIcons.world,
                  iconColor: CupertinoColors.systemIndigo,
                  title: l10n.baota_siteOpen,
                  subtitle: Text(site.name),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openUrl(site);
                  },
                ),
                AppActionRow(
                  icon: TablerIcons.folder,
                  iconColor: CupertinoColors.systemOrange,
                  title: l10n.baota_siteFiles,
                  subtitle: Text(site.path.isEmpty ? '—' : site.path),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openSiteFiles(site);
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppActionGroup(
              children: [
                AppActionRow(
                  icon: TablerIcons.trash,
                  iconColor: CupertinoColors.systemRed,
                  title: l10n.common_delete,
                  subtitle: Text(l10n.baota_deleteSiteTitle),
                  isDestructive: true,
                  trailing: const SizedBox.shrink(),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _confirmDelete(site);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openSiteManagement(BaotaSite site) {
    final id = int.tryParse(site.id);
    if (id == null) {
      showAppErrorToast(context.l10n.baota_operationFailed);
      return;
    }
    final serverId = widget.serverId;
    showActionSheet<void>(
      context: context,
      builder: (_) => ProviderScope(
        overrides: [activeServerIdProvider.overrideWithValue(serverId)],
        child: _BaotaSiteManagementSheet(serverId: serverId, websiteId: id),
      ),
    );
  }

  void _openSiteFiles(BaotaSite site) {
    if (site.path.isEmpty) return;
    final l10n = context.l10n;
    openPanelFilesPage(
      context,
      title: site.name,
      source: BaotaPanelFileSource(
        () => ref.read(baotaRepositoryProvider(widget.serverId).future),
        initial: site.path,
      ),
      labels: baotaFilesLabels(l10n),
      rootLabel: l10n.baota_filesRoot,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sites = ref.watch(baotaSitesProvider(widget.serverId));
    return sites.when(
      loading: () => const PanelFilteredListSkeleton(),
      error: (error, _) => BaotaErrorView(
        error: error,
        onRetry: () => ref.invalidate(baotaSitesProvider(widget.serverId)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return BaotaEmptyView(
            icon: TablerIcons.world_www,
            title: l10n.baota_sitesEmpty,
            onRefresh: _refresh,
          );
        }
        final running = items.where((site) => site.isRunning == true).length;
        final stopped = items.where((site) => site.isRunning == false).length;
        final filtered = _applyFilter(items);
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: _refresh),
            SliverToBoxAdapter(
              child: PanelFilterChips(
                options: [
                  PanelFilterOption(
                    label: l10n.websites_filterAll,
                    count: items.length,
                    color: AppColors.label(context),
                  ),
                  PanelFilterOption(
                    label: l10n.websites_filterRunning,
                    count: running,
                    color: CupertinoColors.systemGreen.resolveFrom(context),
                  ),
                  PanelFilterOption(
                    label: l10n.websites_filterStopped,
                    count: stopped,
                    color: CupertinoColors.systemGrey.resolveFrom(context),
                  ),
                ],
                selectedIndex: _filter.index,
                onChanged: (index) =>
                    setState(() => _filter = _SiteFilter.values[index]),
              ),
            ),
            if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: AppEmptyState(
                  icon: TablerIcons.world_www,
                  title: l10n.baota_siteNoMatch,
                  subtitle: l10n.websites_tryAnotherKeyword,
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 32),
                sliver: SliverList.list(
                  children: [
                    for (final site in filtered)
                      _SiteCard(
                        site: site,
                        busy: _busy.contains(
                          site.id.isNotEmpty ? site.id : site.name,
                        ),
                        onToggle: site.isRunning == null
                            ? null
                            : () => _toggle(site, site.isRunning!),
                        onMenu: () => _showActions(site),
                        onOpenUrl: () => _openUrl(site),
                        onOpenFiles: () => _openSiteFiles(site),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({
    required this.site,
    required this.busy,
    required this.onToggle,
    required this.onMenu,
    required this.onOpenUrl,
    required this.onOpenFiles,
  });

  final BaotaSite site;
  final bool busy;

  /// `null` 表示面板未返回可识别的运行状态，此时禁用启停。
  final VoidCallback? onToggle;
  final VoidCallback onMenu;
  final VoidCallback onOpenUrl;
  final VoidCallback onOpenFiles;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final running = site.isRunning;
    final color = running == true
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : running == false
        ? AppColors.secondaryLabel(context)
        : AppColors.tertiaryLabel(context);

    final statusText = running == null
        ? l10n.common_unknown
        : running
        ? l10n.baota_statusRunning
        : l10n.baota_statusStopped;

    return PanelSiteCard(
      onTap: busy ? null : onMenu,
      onNameTap: busy ? null : onOpenUrl,
      onSubtitleTap: site.path.isEmpty || busy ? null : onOpenFiles,
      name: site.name,
      subtitle: site.path,
      statusLabel: statusText,
      active: running,
      statusColor: color,
      tags: [
        if (site.type.isNotEmpty) site.type.toUpperCase(),
        if (site.domainCount > 0) l10n.websites_domainCount(site.domainCount),
        if (site.sslEndTime.isNotEmpty) 'SSL',
      ],
      remark: site.remark,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            CupertinoButton(
              key: ValueKey(
                'baota-site-toggle-${site.id.isNotEmpty ? site.id : site.name}',
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size.zero,
              color: running == true
                  ? CupertinoColors.systemRed
                        .resolveFrom(context)
                        .withValues(alpha: 0.12)
                  : CupertinoColors.activeBlue
                        .resolveFrom(context)
                        .withValues(alpha: 0.12),
              disabledColor: CupertinoColors.systemGrey.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
              onPressed: onToggle,
              child: Text(
                running == null
                    ? l10n.common_unknown
                    : running
                    ? l10n.baota_stop
                    : l10n.baota_start,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: running == true
                      ? CupertinoColors.systemRed.resolveFrom(context)
                      : running == false
                      ? CupertinoColors.activeBlue.resolveFrom(context)
                      : AppColors.secondaryLabel(context),
                ),
              ),
            ),
          const SizedBox(width: 2),
          CupertinoButton(
            key: ValueKey(
              'baota-site-menu-${site.id.isNotEmpty ? site.id : site.name}',
            ),
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: busy ? null : onMenu,
            child: Icon(
              TablerIcons.dots_vertical,
              size: 16,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// 复用 1Panel 的网站管理面板：宝塔站点同样映射为 [WebsiteDto]，
/// 域名、HTTPS、日志等能力由仓库按面板类型实现。
class _BaotaSiteManagementSheet extends ConsumerWidget {
  const _BaotaSiteManagementSheet({
    required this.serverId,
    required this.websiteId,
  });

  final int serverId;
  final int websiteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(websiteDetailProvider(websiteId));
    return async.when(
      loading: () => const ActionSheetScaffold(
        isAdaptive: true,
        showHandle: false,
        isFloating: true,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 42),
          child: Center(child: CupertinoActivityIndicator()),
        ),
      ),
      error: (error, _) => ActionSheetScaffold(
        isAdaptive: true,
        showHandle: false,
        isFloating: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Text(
            '$error',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ),
      ),
      data: (detail) =>
          _BaotaSiteManagementBody(serverId: serverId, detail: detail),
    );
  }
}

class _BaotaSiteManagementBody extends StatelessWidget {
  const _BaotaSiteManagementBody({
    required this.serverId,
    required this.detail,
  });

  final int serverId;
  final WebsiteDetailDto detail;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final website = detail.website;
    return ActionSheetScaffold(
      isAdaptive: true,
      showHandle: false,
      isFloating: true,
      infoCard: _SiteInfoCard(
        site: BaotaSite(
          id: '${website.id}',
          name: website.primaryDomain,
          path: website.sitePath,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSectionHeader(
            title: l10n.websites_settings,
            icon: TablerIcons.world_cog,
          ),
          AppActionGroup(
            children: [
              AppActionRow(
                icon: TablerIcons.at,
                iconColor: CupertinoColors.systemBlue,
                title: l10n.websites_domainSettings,
                subtitle: Text(
                  l10n.websites_domainCount(detail.domains.length),
                ),
                onTap: () => showWebsiteDomainSheet(
                  context,
                  websiteId: website.id,
                  title: website.primaryDomain,
                ),
              ),
              AppActionRow(
                icon: TablerIcons.shield_lock,
                iconColor: CupertinoColors.systemGreen,
                title: 'HTTPS',
                subtitle: Text(
                  detail.ssl == null
                      ? l10n.websites_sslDisabledTitle
                      : l10n.websites_sslEnabledTitle,
                ),
                onTap: () => showWebsiteHttpsSheet(
                  context,
                  websiteId: website.id,
                  title: website.primaryDomain,
                ),
              ),
              AppActionRow(
                icon: TablerIcons.file_text,
                iconColor: CupertinoColors.systemIndigo,
                title: l10n.websites_logs,
                subtitle: Text(l10n.websites_logsSubtitle),
                onTap: () => showWebsiteLogSheet(context, detail: detail),
              ),
            ],
          ),
          const SizedBox(height: 22),
          AppSectionHeader(
            title: l10n.baota_siteSettingsTitle,
            icon: TablerIcons.settings_cog,
          ),
          AppActionGroup(
            children: [
              AppActionRow(
                icon: TablerIcons.adjustments_horizontal,
                iconColor: CupertinoColors.systemPurple,
                title: l10n.baota_siteSettingsTitle,
                subtitle: Text(l10n.baota_siteSettingsSubtitle),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => BaotaSiteSettingsPage(
                        serverId: serverId,
                        websiteId: website.id,
                        siteName: website.primaryDomain,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SiteInfoCard extends StatelessWidget {
  const _SiteInfoCard({required this.site});

  final BaotaSite site;

  @override
  Widget build(BuildContext context) {
    return ActionSheetInfoCard(
      leading: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: CupertinoColors.systemGreen
              .resolveFrom(context)
              .withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Icon(
          TablerIcons.world_www,
          size: 26,
          color: CupertinoColors.systemGreen.resolveFrom(context),
        ),
      ),
      title: site.name,
      subtitle: site.path,
      trailing: StatusPill(
        label: site.isRunning == true
            ? context.l10n.baota_statusRunning
            : site.isRunning == false
            ? context.l10n.baota_statusStopped
            : context.l10n.common_unknown,
        active: site.isRunning,
      ),
    );
  }
}
