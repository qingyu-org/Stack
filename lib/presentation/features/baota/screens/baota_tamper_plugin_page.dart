import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_tamper_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_tamper_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_plugin_feature_providers.dart';
import '../widgets/baota_plugin_widgets.dart';

/// 宝塔网站防篡改（`tamper_proof` 插件）概览页。
class BaotaTamperPluginPage extends ConsumerStatefulWidget {
  const BaotaTamperPluginPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaTamperPluginPage> createState() =>
      _BaotaTamperPluginPageState();
}

class _BaotaTamperPluginPageState
    extends ConsumerState<BaotaTamperPluginPage> {
  String? _busy;

  Future<BaotaTamperApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaTamperApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(baotaTamperOverviewProvider(widget.serverId));
  }

  Future<void> _run(
    String busyKey,
    Future<void> Function(BaotaTamperApi api) action,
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

  void _openSite(BaotaTamperSite site) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaTamperSitePage(
          serverId: widget.serverId,
          siteName: site.siteName,
        ),
      ),
    );
  }

  void _openOperationLogs() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) =>
            BaotaTamperOperationLogsPage(serverId: widget.serverId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaTamperOverviewProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_tamperTitle,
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
                    icon: TablerIcons.shield_off,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (overview) => SliverList.list(
                children: [
                  _ServiceCard(
                    running: overview.serviceRunning,
                    busy: _busy == 'service',
                    onToggle: _busy == null
                        ? (value) => _run(
                            'service',
                            (api) => api.setServiceRunning(value),
                          )
                        : null,
                  ),
                  const SizedBox(height: 8),
                  BaotaPluginMetricGrid(
                    metrics: [
                      BaotaPluginMetric(
                        l10n.baota_tamperProtectedCount,
                        '${overview.protectedCount}',
                      ),
                      BaotaPluginMetric(
                        l10n.baota_tamperChanges,
                        '${overview.counts.total}',
                      ),
                      BaotaPluginMetric(
                        l10n.baota_tamperModify,
                        '${overview.counts.modify}',
                      ),
                      BaotaPluginMetric(
                        l10n.baota_tamperCreate,
                        '${overview.counts.create}',
                      ),
                      BaotaPluginMetric(
                        l10n.baota_tamperDelete,
                        '${overview.counts.delete}',
                      ),
                      BaotaPluginMetric(
                        l10n.baota_tamperMove,
                        '${overview.counts.move}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PanelListCard(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    onTap: _openOperationLogs,
                    child: Row(
                      children: [
                        Icon(
                          TablerIcons.history,
                          size: 18,
                          color: AppColors.secondaryLabel(context),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.baota_tamperOperationLogs,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.label(context),
                            ),
                          ),
                        ),
                        Icon(
                          TablerIcons.chevron_right,
                          size: 17,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ],
                    ),
                  ),
                  BaotaPluginSectionTitle(text: l10n.baota_tamperSites),
                  if (overview.sites.isEmpty)
                    PanelListCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          l10n.baota_tamperNoSites,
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
                      _TamperSiteCard(
                        site: site,
                        busy: _busy == 'site:${site.siteName}',
                        enabled: _busy == null,
                        onToggle: (value) => _run(
                          'site:${site.siteName}',
                          (api) => api.setSiteEnabled(site.siteName, value),
                        ),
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

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.running,
    required this.busy,
    required this.onToggle,
  });

  final bool running;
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
              color: CupertinoColors.systemGreen
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              TablerIcons.shield_check,
              size: 19,
              color: CupertinoColors.systemGreen.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_tamperService,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  running
                      ? l10n.baota_statusRunning
                      : l10n.baota_statusStopped,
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
            CupertinoSwitch(value: running, onChanged: onToggle),
        ],
      ),
    );
  }
}

class _TamperSiteCard extends StatelessWidget {
  const _TamperSiteCard({
    required this.site,
    required this.busy,
    required this.enabled,
    required this.onToggle,
    required this.onOpen,
  });

  final BaotaTamperSite site;
  final bool busy;
  final bool enabled;
  final ValueChanged<bool> onToggle;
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
                  site.siteName,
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
          if (site.path.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              site.path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l10n.baota_tamperTotalChanges} ${site.counts.total} · '
                  '${l10n.baota_tamperModify} ${site.counts.modify} · '
                  '${l10n.baota_tamperCreate} ${site.counts.create}',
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
                  onChanged: enabled ? onToggle : null,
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

/// 单站点防篡改配置页：排除目录、受保护扩展名与变更日志。
class BaotaTamperSitePage extends ConsumerStatefulWidget {
  const BaotaTamperSitePage({
    super.key,
    required this.serverId,
    required this.siteName,
  });

  final int serverId;
  final String siteName;

  @override
  ConsumerState<BaotaTamperSitePage> createState() =>
      _BaotaTamperSitePageState();
}

class _BaotaTamperSitePageState extends ConsumerState<BaotaTamperSitePage> {
  String _day = '';
  String? _busy;

  Future<BaotaTamperApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaTamperApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(baotaTamperOverviewProvider(widget.serverId));
    if (_day.isEmpty) {
      ref.invalidate(
        baotaTamperLogsProvider((
          serverId: widget.serverId,
          siteName: widget.siteName,
          day: '',
        )),
      );
    }
  }

  Future<void> _runAction(
    String busyKey,
    Future<void> Function(BaotaTamperApi api) action,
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

  Future<void> _addEntry({
    required String title,
    required String label,
    required String hint,
    required Future<void> Function(BaotaTamperApi api, String value) submit,
  }) async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    final saved = await showActionSheet<bool>(
      context: context,
      builder: (_) => PanelFormSheet(
        title: title,
        icon: TablerIcons.plus,
        fields: [
          PanelFormField(
            controller: controller,
            label: label,
            placeholder: hint,
            autofocus: true,
          ),
        ],
        submitLabel: l10n.baota_pluginAdd,
        onSubmit: () async {
          final value = controller.text.trim();
          if (value.isEmpty) return false;
          await submit(await _api(), value);
          return true;
        },
      ),
    );
    controller.dispose();
    if (saved == true && mounted) {
      _refresh();
      showAppSuccessToast(l10n.common_saved);
    }
  }

  Future<void> _removeEntry({
    required String value,
    required Future<void> Function(BaotaTamperApi api) submit,
  }) async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_pluginDelete,
      content: value,
      icon: TablerIcons.trash,
      confirmText: l10n.baota_pluginDelete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _runAction('remove', submit);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final overviewAsync = ref.watch(
      baotaTamperOverviewProvider(widget.serverId),
    );
    final logsAsync = ref.watch(
      baotaTamperLogsProvider((
        serverId: widget.serverId,
        siteName: widget.siteName,
        day: _day,
      )),
    );
    return FrostedScaffold(
      title: l10n.baota_tamperSiteDetail,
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
                Text(
                  widget.siteName,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 12),
                overviewAsync.when(
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: CupertinoActivityIndicator(),
                    ),
                  ),
                  error: (error, _) => AppEmptyState(
                    icon: TablerIcons.shield_off,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () => ref.invalidate(
                      baotaTamperOverviewProvider(widget.serverId),
                    ),
                  ),
                  data: (overview) {
                    final site = overview.sites
                        .where((item) => item.siteName == widget.siteName)
                        .firstOrNull;
                    if (site == null) {
                      return AppEmptyState(
                        icon: TablerIcons.shield_off,
                        title: l10n.baota_tamperNoSites,
                      );
                    }
                    return _buildSiteDetail(context, site, logsAsync);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSiteDetail(
    BuildContext context,
    BaotaTamperSite site,
    AsyncValue<BaotaTamperSiteLogs> logsAsync,
  ) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.baota_tamperPath,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      site.path.isEmpty ? '-' : site.path,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.label(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_busy == 'site')
                const CupertinoActivityIndicator(radius: 8)
              else
                CupertinoSwitch(
                  value: site.enabled,
                  onChanged: _busy != null
                      ? null
                      : (value) => _runAction(
                          'site',
                          (api) => api.setSiteEnabled(site.siteName, value),
                        ),
                ),
            ],
          ),
        ),
        BaotaPluginSectionTitle(text: l10n.baota_tamperExcludes),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (site.excludePaths.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    l10n.baota_tamperNoExcludes,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                )
              else
                for (final path in site.excludePaths)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            path,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.label(context),
                            ),
                          ),
                        ),
                        BaotaPluginActionButton(
                          label: l10n.common_delete,
                          destructive: true,
                          onTap: _busy != null
                              ? null
                              : () => _removeEntry(
                                  value: path,
                                  submit: (api) => api.removeExcludePath(
                                    site.siteName,
                                    path,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: BaotaPluginActionButton(
                  label: l10n.baota_pluginAdd,
                  icon: TablerIcons.plus,
                  onTap: _busy != null
                      ? null
                      : () => _addEntry(
                          title: l10n.baota_tamperExcludes,
                          label: l10n.baota_tamperExcludes,
                          hint: l10n.baota_tamperAddExcludeHint,
                          submit: (api, value) =>
                              api.addExcludePath(site.siteName, value),
                        ),
                ),
              ),
            ],
          ),
        ),
        BaotaPluginSectionTitle(text: l10n.baota_tamperProtectExts),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (site.protectExts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    l10n.baota_tamperNoProtectExts,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final ext in site.protectExts)
                      Container(
                        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
                        decoration: BoxDecoration(
                          color: AppColors.tertiaryBackground(
                            context,
                          ).withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              ext,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.label(context),
                              ),
                            ),
                            CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              minimumSize: Size.zero,
                              onPressed: _busy != null
                                  ? null
                                  : () => _removeEntry(
                                      value: ext,
                                      submit: (api) =>
                                          api.removeProtectExt(
                                            site.siteName,
                                            ext,
                                          ),
                                    ),
                              child: Icon(
                                TablerIcons.x,
                                size: 13,
                                color: AppColors.secondaryLabel(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: BaotaPluginActionButton(
                  label: l10n.baota_pluginAdd,
                  icon: TablerIcons.plus,
                  onTap: _busy != null
                      ? null
                      : () => _addEntry(
                          title: l10n.baota_tamperProtectExts,
                          label: l10n.baota_tamperProtectExts,
                          hint: l10n.baota_tamperAddExtHint,
                          submit: (api, value) =>
                              api.addProtectExt(site.siteName, value),
                        ),
                ),
              ),
            ],
          ),
        ),
        BaotaPluginSectionTitle(text: l10n.baota_tamperLogs),
        logsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CupertinoActivityIndicator()),
          ),
          error: (error, _) => AppEmptyState(
            icon: TablerIcons.file_alert,
            title: l10n.baota_loadFailed,
            subtitle: '$error',
            actionLabel: l10n.common_retry,
            onAction: () => ref.invalidate(
              baotaTamperLogsProvider((
                serverId: widget.serverId,
                siteName: widget.siteName,
                day: _day,
              )),
            ),
          ),
          data: (logs) {
            final effectiveDay = _day.isEmpty ? logs.selectedDay : _day;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (logs.days.isNotEmpty)
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: logs.days.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final day = logs.days[index];
                        final selected = day == effectiveDay;
                        return CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          color: selected
                              ? CupertinoColors.activeBlue
                                  .resolveFrom(context)
                                  .withValues(alpha: 0.9)
                              : AppColors.tertiaryBackground(
                                  context,
                                ).withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                          onPressed: () => setState(() => _day = day),
                          child: Text(
                            day,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? CupertinoColors.white
                                  : AppColors.label(context),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                PanelListCard(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: logs.logs.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            l10n.baota_tamperNoLogs,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.secondaryLabel(context),
                            ),
                          ),
                        )
                      : Column(
                          children: [
                            for (final entry in logs.logs)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (entry.time.isNotEmpty)
                                          Text(
                                            entry.time,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: AppColors.secondaryLabel(
                                                context,
                                              ),
                                            ),
                                          ),
                                        if (entry.type.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          StatusPill(
                                            label: entry.type,
                                            active: false,
                                            inactiveColor: CupertinoColors
                                                .systemOrange
                                                .resolveFrom(context),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (entry.path.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        entry.path,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.label(context),
                                        ),
                                      ),
                                    ],
                                    if (entry.detail.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        entry.detail,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.tertiaryLabel(
                                            context,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// 防篡改操作日志页。
class BaotaTamperOperationLogsPage extends ConsumerWidget {
  const BaotaTamperOperationLogsPage({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(baotaTamperOperationLogsProvider(serverId));
    return FrostedScaffold(
      title: l10n.baota_tamperOperationLogs,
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
                itemHeight: 64,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.history,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () => ref.invalidate(
                      baotaTamperOperationLogsProvider(serverId),
                    ),
                  ),
                ),
              ),
              data: (logs) => logs.isEmpty
                  ? SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 48),
                        child: AppEmptyState(
                          icon: TablerIcons.history,
                          title: l10n.baota_tamperNoOperationLogs,
                        ),
                      ),
                    )
                  : SliverList.list(
                      children: [
                        for (final log in logs)
                          PanelListCard(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  log.time,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.secondaryLabel(context),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  log.log,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.35,
                                    color: AppColors.label(context),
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
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
