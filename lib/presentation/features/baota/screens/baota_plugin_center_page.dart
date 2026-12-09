import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_plugin_api.dart';
import '../../../../data/dto/baota/baota_plugin_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../plugins/baota_plugin_specs.dart';
import '../providers/baota_plugin_provider.dart';
import '../providers/baota_providers.dart';
import 'baota_waf_page.dart';

/// 宝塔插件中心：五个目标插件的安装状态、安装入口与已适配页面。
class BaotaPluginCenterPage extends ConsumerStatefulWidget {
  const BaotaPluginCenterPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaPluginCenterPage> createState() =>
      _BaotaPluginCenterPageState();
}

class _BaotaPluginCenterPageState extends ConsumerState<BaotaPluginCenterPage> {
  String? _busyPlugin;

  Future<void> _install(BaotaPluginSpec spec, BaotaPluginInfo info) async {
    final l10n = context.l10n;
    if (_busyPlugin != null) return;
    final confirmed = await showAppConfirmSheet(
      context,
      title: '${_titleFor(context, spec)} · ${l10n.baota_pluginInstall}',
      content: l10n.baota_pluginInstallConfirmContent,
      icon: spec.icon,
      confirmText: l10n.baota_pluginInstall,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyPlugin = spec.id);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaPluginApi(client).install(info.name);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_pluginInstalledToast);
      _refresh();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_pluginInstallFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busyPlugin = null);
    }
  }

  void _refresh() {
    ref.invalidate(baotaPluginCatalogProvider(widget.serverId));
    ref.invalidate(baotaWafProvider(widget.serverId));
    ref.invalidate(baotaWafAvailableProvider(widget.serverId));
  }

  void _open(BaotaPluginSpec spec) {
    if (spec.id != 'btwaf') return;
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaWafPage(serverId: widget.serverId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaPluginCatalogProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_pluginCenterTitle,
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            sliver: async.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 5,
                itemHeight: 88,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.package_off,
                    title: l10n.baota_pluginCheckFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (catalog) => SliverList.list(
                children: [
                  _SummaryCard(
                    installed: catalog.installedCount,
                    total: catalog.entries.length,
                  ),
                  const SizedBox(height: 10),
                  for (final entry in catalog.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _PluginCard(
                        entry: entry,
                        busy: _busyPlugin == entry.spec.id,
                        title: _titleFor(context, entry.spec),
                        subtitle: _subtitleFor(context, entry.spec),
                        onInstall: entry.info != null && entry.info!.canInstall
                            ? () => _install(entry.spec, entry.info!)
                            : null,
                        installEnabled: _busyPlugin == null,
                        onOpen:
                            entry.info?.installed == true &&
                                entry.spec.id == 'btwaf'
                            ? () => _open(entry.spec)
                            : null,
                        onRetry: entry.error != null
                            ? () => ref.invalidate(
                                baotaPluginCatalogProvider(widget.serverId),
                              )
                            : null,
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

  String _titleFor(BuildContext context, BaotaPluginSpec spec) {
    final l10n = context.l10n;
    return switch (spec.id) {
      'monitor' => l10n.baota_pluginSiteMonitor,
      'btwaf' => l10n.baota_wafTitle,
      'tamper_proof' => l10n.baota_pluginTamper,
      'syssafe' => l10n.baota_pluginSyssafe,
      'openclaw' => l10n.baota_pluginOpenclaw,
      _ => spec.id,
    };
  }

  String _subtitleFor(BuildContext context, BaotaPluginSpec spec) {
    final l10n = context.l10n;
    return switch (spec.id) {
      'monitor' => l10n.baota_pluginSiteMonitorSubtitle,
      'btwaf' => l10n.baota_wafSubtitle,
      'tamper_proof' => l10n.baota_pluginTamperSubtitle,
      'syssafe' => l10n.baota_pluginSyssafeSubtitle,
      'openclaw' => l10n.baota_pluginOpenclawSubtitle,
      _ => '',
    };
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.installed, required this.total});

  final int installed;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = total == 0 ? 0.0 : installed / total;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: CupertinoColors.systemIndigo
                      .resolveFrom(context)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  TablerIcons.plug_connected,
                  size: 19,
                  color: CupertinoColors.systemIndigo.resolveFrom(context),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.baota_pluginCenterTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.label(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.baota_pluginCenterSubtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$installed / $total',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Container(
              height: 5,
              color: AppColors.tertiaryBackground(
                context,
              ).withValues(alpha: 0.6),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        CupertinoColors.systemIndigo.resolveFrom(context),
                        CupertinoColors.systemTeal.resolveFrom(context),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PluginCard extends StatelessWidget {
  const _PluginCard({
    required this.entry,
    required this.busy,
    required this.title,
    required this.subtitle,
    required this.onInstall,
    required this.installEnabled,
    required this.onOpen,
    required this.onRetry,
  });

  final BaotaPluginCatalogEntry entry;
  final bool busy;
  final String title;
  final String subtitle;
  final VoidCallback? onInstall;
  final bool installEnabled;
  final VoidCallback? onOpen;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spec = entry.spec;
    final info = entry.info;
    final installed = info?.installed ?? false;
    final accent = Color(spec.accent);
    final version = installed
        ? (info?.installedVersion ?? '')
        : (info?.availableVersion ?? '');
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      onTap: onOpen,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(spec.icon, size: 20, color: accent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.label(context),
                            ),
                          ),
                        ),
                        if (info != null)
                          StatusPill(
                            label: installed
                                ? l10n.baota_pluginInstalled
                                : l10n.baota_pluginNotInstalled,
                            active: installed,
                            inactiveColor: AppColors.secondaryLabel(context),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.35,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  _footerText(context, installed, version),
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ),
              if (onInstall != null)
                _CardAction(
                  label: busy
                      ? l10n.baota_pluginInstalling
                      : l10n.baota_pluginInstall,
                  filled: true,
                  enabled: installEnabled && !busy,
                  loading: busy,
                  onTap: onInstall,
                )
              else if (onRetry != null)
                _CardAction(
                  label: l10n.common_retry,
                  filled: false,
                  onTap: onRetry!,
                )
              else if (onOpen != null)
                Icon(
                  TablerIcons.chevron_right,
                  size: 18,
                  color: AppColors.tertiaryLabel(context),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _footerText(BuildContext context, bool installed, String version) {
    final l10n = context.l10n;
    if (entry.error != null) return l10n.baota_pluginCheckFailed;
    if (entry.info == null) return l10n.baota_pluginUnavailable;
    if (installed) {
      if (entry.spec.id != 'btwaf') return l10n.baota_pluginAdapting;
      return version.isEmpty
          ? l10n.baota_pluginInstalled
          : '${l10n.baota_pluginVersion} $version';
    }
    return version.isEmpty
        ? l10n.baota_pluginNotInstalled
        : '${l10n.baota_pluginVersion} $version';
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({
    required this.label,
    required this.filled,
    required this.onTap,
    this.enabled = true,
    this.loading = false,
  });

  final String label;
  final bool filled;
  final VoidCallback? onTap;
  final bool enabled;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      minimumSize: Size.zero,
      color: filled ? accent.withValues(alpha: enabled ? 1 : 0.4) : null,
      borderRadius: BorderRadius.circular(8),
      onPressed: enabled ? onTap : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading) ...[
            const SizedBox(
              width: 11,
              height: 11,
              child: CupertinoActivityIndicator(
                radius: 5.5,
                color: CupertinoColors.white,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: filled
                  ? CupertinoColors.white.withValues(alpha: enabled ? 1 : 0.7)
                  : accent.withValues(alpha: enabled ? 1 : 0.45),
            ),
          ),
        ],
      ),
    );
  }
}
