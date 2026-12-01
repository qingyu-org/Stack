import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

class BaotaSitesTab extends ConsumerStatefulWidget {
  const BaotaSitesTab({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaSitesTab> createState() => _BaotaSitesTabState();
}

class _BaotaSitesTabState extends ConsumerState<BaotaSitesTab> {
  final Set<String> _busy = {};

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
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(l10n.baota_deleteSiteTitle),
        content: Text(l10n.baota_deleteSiteMessage(site.name)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.common_cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.common_delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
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

  void _showActions(BaotaSite site) {
    final l10n = context.l10n;
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(site.name),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(sheetContext).pop();
              _confirmDelete(site);
            },
            child: Text(l10n.common_delete),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(l10n.common_cancel),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sites = ref.watch(baotaSitesProvider(widget.serverId));
    return sites.when(
      loading: () => const BaotaLoadingView(),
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
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: _refresh),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
              sliver: SliverList.list(
                children: [
                  for (final site in items)
                    _SiteCard(
                      site: site,
                      busy: _busy.contains(
                        site.id.isNotEmpty ? site.id : site.name,
                      ),
                      onToggle: site.isRunning == null
                          ? null
                          : () => _toggle(site, site.isRunning!),
                      onMenu: () => _showActions(site),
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
  });

  final BaotaSite site;
  final bool busy;

  /// `null` 表示面板未返回可识别的运行状态，此时禁用启停。
  final VoidCallback? onToggle;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final running = site.isRunning;
    final color = running == true
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : running == false
        ? AppColors.secondaryLabel(context)
        : AppColors.tertiaryLabel(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(TablerIcons.world_www, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  site.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  site.path.isEmpty ? '—' : site.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          running == null
                              ? l10n.common_unknown
                              : running
                              ? l10n.baota_statusRunning
                              : l10n.baota_statusStopped,
                          style: TextStyle(fontSize: 11, color: color),
                        ),
                      ],
                    ),
                    if (site.type.isNotEmpty)
                      _SiteMeta(text: site.type.toUpperCase()),
                    if (site.domainCount > 0)
                      _SiteMeta(
                        icon: TablerIcons.world,
                        text: '${site.domainCount}',
                      ),
                    if (site.sslEndTime.isNotEmpty)
                      _SiteMeta(icon: TablerIcons.lock, text: 'SSL'),
                  ],
                ),
                if (site.remark.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    site.remark,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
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

class _SiteMeta extends StatelessWidget {
  const _SiteMeta({this.icon, required this.text});

  final IconData? icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 10, color: AppColors.tertiaryLabel(context)),
          const SizedBox(width: 2),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: AppColors.tertiaryLabel(context),
          ),
        ),
      ],
    );
  }
}
