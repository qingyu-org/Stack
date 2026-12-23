import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_syssafe_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_syssafe_dtos.dart';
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

/// 宝塔系统加固（`syssafe` 插件）概览页。
class BaotaSysSafePluginPage extends ConsumerStatefulWidget {
  const BaotaSysSafePluginPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaSysSafePluginPage> createState() =>
      _BaotaSysSafePluginPageState();
}

class _BaotaSysSafePluginPageState
    extends ConsumerState<BaotaSysSafePluginPage> {
  String? _busy;

  Future<BaotaSysSafeApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaSysSafeApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(baotaSysSafeStatusProvider(widget.serverId));
  }

  Future<void> _run(
    String busyKey,
    Future<void> Function(BaotaSysSafeApi api) action,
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

  void _openItem(BaotaSysSafeItem item) {
    final page = switch (item.key) {
      'ssh' => BaotaSysSafeSshPage(serverId: widget.serverId, item: item),
      'process' => BaotaSysSafeProcessPage(
        serverId: widget.serverId,
        item: item,
      ),
      _ => BaotaSysSafeConfigPage(serverId: widget.serverId, item: item),
    };
    Navigator.of(
      context,
    ).push(CupertinoPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaSysSafeStatusProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_syssafeTitle,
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
                itemHeight: 76,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.lock_off,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (status) => SliverList.list(
                children: [
                  _MasterCard(
                    status: status,
                    busy: _busy == 'master',
                    onToggle: _busy == null
                        ? (value) => _run(
                            'master',
                            (api) => api.setEnabled(value),
                          )
                        : null,
                  ),
                  const SizedBox(height: 8),
                  BaotaPluginMetricGrid(
                    metrics: [
                      BaotaPluginMetric(
                        l10n.baota_syssafeEnabledCount,
                        '${status.enabledCount} / ${status.items.length}',
                      ),
                    ],
                  ),
                  BaotaPluginSectionTitle(text: l10n.baota_syssafeItems),
                  if (status.items.isEmpty)
                    PanelListCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          l10n.baota_syssafeNoItems,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    )
                  else
                    for (final item in status.items)
                      _ItemCard(
                        item: item,
                        busy: _busy == 'item:${item.key}',
                        enabled: _busy == null,
                        onToggle: (value) => _run(
                          'item:${item.key}',
                          (api) => api.setItemEnabled(item.key, value),
                        ),
                        onOpen: () => _openItem(item),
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

class _MasterCard extends StatelessWidget {
  const _MasterCard({
    required this.status,
    required this.busy,
    required this.onToggle,
  });

  final BaotaSysSafeStatus status;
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
              color: CupertinoColors.systemOrange
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              TablerIcons.lock_square,
              size: 19,
              color: CupertinoColors.systemOrange.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_syssafeMasterSwitch,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  status.enabled
                      ? l10n.baota_pluginEnabled
                      : l10n.baota_pluginDisabled,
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
            CupertinoSwitch(value: status.enabled, onChanged: onToggle),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.busy,
    required this.enabled,
    required this.onToggle,
    required this.onOpen,
  });

  final BaotaSysSafeItem item;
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
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name.isEmpty ? item.key : item.name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.35,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                StatusPill(
                  label: item.enabled ? l10n.baota_wafOn : l10n.baota_wafOff,
                  active: item.enabled,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            CupertinoSwitch(
              value: item.enabled,
              onChanged: enabled ? onToggle : null,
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

/// 系统加固项配置页：受保护路径列表 + 添加/删除。
class BaotaSysSafeConfigPage extends ConsumerStatefulWidget {
  const BaotaSysSafeConfigPage({
    super.key,
    required this.serverId,
    required this.item,
  });

  final int serverId;
  final BaotaSysSafeItem item;

  @override
  ConsumerState<BaotaSysSafeConfigPage> createState() =>
      _BaotaSysSafeConfigPageState();
}

class _BaotaSysSafeConfigPageState
    extends ConsumerState<BaotaSysSafeConfigPage> {
  String? _busy;

  Future<BaotaSysSafeApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaSysSafeApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(
      baotaSysSafeConfigProvider((
        serverId: widget.serverId,
        key: widget.item.key,
      )),
    );
    ref.invalidate(baotaSysSafeStatusProvider(widget.serverId));
  }

  Future<void> _runAction(
    String busyKey,
    Future<void> Function(BaotaSysSafeApi api) action,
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

  Future<void> _addPath() async {
    final l10n = context.l10n;
    final pathController = TextEditingController();
    final modeController = TextEditingController();
    var chattr = 'i';
    final saved = await showActionSheet<bool>(
      context: context,
      builder: (_) => PanelFormSheet(
        title: l10n.baota_syssafeAddPath,
        icon: TablerIcons.folder,
        fields: [
          PanelFormField(
            controller: pathController,
            label: l10n.baota_tamperPath,
            placeholder: l10n.baota_syssafePathHint,
            autofocus: true,
          ),
          PanelFormField(
            controller: modeController,
            label: l10n.baota_syssafePermissions,
            placeholder: l10n.baota_syssafePermissionsHint,
          ),
        ],
        footer: StatefulBuilder(
          builder: (context, setSheetState) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_syssafeMode,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(height: 6),
                CupertinoSlidingSegmentedControl<String>(
                  groupValue: chattr,
                  children: {
                    'i': Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(l10n.baota_syssafeReadOnly),
                    ),
                    'a': Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(l10n.baota_syssafeAppend),
                    ),
                  },
                  onValueChanged: (value) {
                    if (value == null) return;
                    setSheetState(() => chattr = value);
                  },
                ),
              ],
            );
          },
        ),
        submitLabel: l10n.baota_pluginAdd,
        onSubmit: () async {
          final path = pathController.text.trim();
          if (path.isEmpty) return false;
          final api = await _api();
          await api.addSafePath(
            key: widget.item.key,
            path: path,
            chattr: chattr,
            dMode: modeController.text.trim(),
          );
          return true;
        },
      ),
    );
    pathController.dispose();
    modeController.dispose();
    if (saved == true && mounted) {
      _refresh();
      showAppSuccessToast(l10n.common_saved);
    }
  }

  Future<void> _removePath(String path) async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_pluginDelete,
      content: path,
      icon: TablerIcons.trash,
      confirmText: l10n.baota_pluginDelete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _runAction(
      'remove:$path',
      (api) => api.removeSafePath(key: widget.item.key, path: path),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(
      baotaSysSafeConfigProvider((
        serverId: widget.serverId,
        key: widget.item.key,
      )),
    );
    return FrostedScaffold(
      title: widget.item.name.isEmpty ? widget.item.key : widget.item.name,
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
                itemCount: 3,
                itemHeight: 64,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.folder_off,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (config) => SliverList.list(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.baota_syssafeConfig,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.label(context),
                          ),
                        ),
                      ),
                      BaotaPluginActionButton(
                        label: l10n.baota_syssafeAddPath,
                        icon: TablerIcons.plus,
                        filled: true,
                        onTap: _busy == null ? _addPath : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (config.paths.isEmpty)
                    PanelListCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          l10n.baota_syssafeNoPaths,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    )
                  else
                    for (final path in config.paths)
                      PanelListCard(
                        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    path.path,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.label(context),
                                    ),
                                  ),
                                ),
                                BaotaPluginActionButton(
                                  label: l10n.common_delete,
                                  destructive: true,
                                  onTap: _busy != null
                                      ? null
                                      : () => _removePath(path.path),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                StatusPill(
                                  label: path.chattr == 'a'
                                      ? l10n.baota_syssafeAppend
                                      : l10n.baota_syssafeReadOnly,
                                  active: null,
                                ),
                                StatusPill(
                                  label: path.state
                                      ? l10n.baota_syssafeProtected
                                      : l10n.baota_syssafeUnprotected,
                                  active: path.state,
                                ),
                                if (path.sMode.isNotEmpty)
                                  Text(
                                    path.sMode == path.dMode || path.dMode.isEmpty
                                        ? path.sMode
                                        : '${path.sMode} → ${path.dMode}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.secondaryLabel(context),
                                    ),
                                  ),
                              ],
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

/// SSH 加固策略与封锁 IP 管理。
class BaotaSysSafeSshPage extends ConsumerStatefulWidget {
  const BaotaSysSafeSshPage({
    super.key,
    required this.serverId,
    required this.item,
  });

  final int serverId;
  final BaotaSysSafeItem item;

  @override
  ConsumerState<BaotaSysSafeSshPage> createState() =>
      _BaotaSysSafeSshPageState();
}

class _BaotaSysSafeSshPageState extends ConsumerState<BaotaSysSafeSshPage> {
  String? _busy;

  Future<BaotaSysSafeApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaSysSafeApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(baotaSysSafeSshConfigProvider(widget.serverId));
    ref.invalidate(baotaSysSafeBlockedIpsProvider(widget.serverId));
  }

  Future<void> _runAction(
    String busyKey,
    Future<void> Function(BaotaSysSafeApi api) action,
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

  Future<void> _editConfig(BaotaSysSshConfig config) async {
    final l10n = context.l10n;
    final cycle = TextEditingController(text: '${config.cycle}');
    final limit = TextEditingController(text: '${config.limit}');
    final count = TextEditingController(text: '${config.limitCount}');
    final saved = await showActionSheet<bool>(
      context: context,
      builder: (_) => PanelFormSheet(
        title: l10n.baota_syssafeSshConfig,
        icon: TablerIcons.terminal_2,
        fields: [
          PanelFormField(
            controller: cycle,
            label: l10n.baota_syssafeSshCycle,
            keyboardType: TextInputType.number,
          ),
          PanelFormField(
            controller: limit,
            label: l10n.baota_syssafeSshLimit,
            keyboardType: TextInputType.number,
          ),
          PanelFormField(
            controller: count,
            label: l10n.baota_syssafeSshLimitCount,
            keyboardType: TextInputType.number,
          ),
        ],
        submitLabel: l10n.common_save,
        onSubmit: () async {
          final c = int.tryParse(cycle.text.trim());
          final l = int.tryParse(limit.text.trim());
          final n = int.tryParse(count.text.trim());
          if (c == null || l == null || n == null) return false;
          final api = await _api();
          await api.saveSshConfig(cycle: c, limit: l, limitCount: n);
          return true;
        },
      ),
    );
    cycle.dispose();
    limit.dispose();
    count.dispose();
    if (saved == true && mounted) {
      _refresh();
      showAppSuccessToast(l10n.common_saved);
    }
  }

  Future<void> _addBlockedIp() async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    final saved = await showActionSheet<bool>(
      context: context,
      builder: (_) => PanelFormSheet(
        title: l10n.baota_syssafeSshBlocked,
        icon: TablerIcons.ban,
        fields: [
          PanelFormField(
            controller: controller,
            label: 'IP',
            placeholder: l10n.baota_syssafeBlockIpHint,
            autofocus: true,
          ),
        ],
        submitLabel: l10n.baota_syssafeBlockIp,
        onSubmit: () async {
          final ip = controller.text.trim();
          if (ip.isEmpty) return false;
          final api = await _api();
          await api.addBlockedIp(ip);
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

  String _formatEnd(String end) {
    if (end.trim().isEmpty) return '';
    final number = int.tryParse(end.trim());
    if (number == null) return end;
    final millis = number > 1000000000000 ? number : number * 1000;
    final date = DateTime.fromMillisecondsSinceEpoch(millis);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final configAsync = ref.watch(
      baotaSysSafeSshConfigProvider(widget.serverId),
    );
    final blockedAsync = ref.watch(
      baotaSysSafeBlockedIpsProvider(widget.serverId),
    );
    return FrostedScaffold(
      title: widget.item.name.isEmpty ? l10n.baota_syssafeSshConfig : widget.item.name,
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
                BaotaPluginSectionTitle(text: l10n.baota_syssafeSshConfig),
                configAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CupertinoActivityIndicator()),
                  ),
                  error: (error, _) => AppEmptyState(
                    icon: TablerIcons.terminal_2,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () => ref.invalidate(
                      baotaSysSafeSshConfigProvider(widget.serverId),
                    ),
                  ),
                  data: (config) => PanelListCard(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InfoLine(
                          label: l10n.baota_syssafeSshCycle,
                          value: '${config.cycle}',
                        ),
                        _InfoLine(
                          label: l10n.baota_syssafeSshLimit,
                          value: '${config.limit}',
                        ),
                        _InfoLine(
                          label: l10n.baota_syssafeSshLimitCount,
                          value: '${config.limitCount}',
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: BaotaPluginActionButton(
                            label: l10n.common_edit,
                            icon: TablerIcons.edit,
                            filled: true,
                            onTap: _busy == null
                                ? () => _editConfig(config)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: BaotaPluginSectionTitle(
                        text: l10n.baota_syssafeSshBlocked,
                      ),
                    ),
                    BaotaPluginActionButton(
                      label: l10n.baota_syssafeBlockIp,
                      icon: TablerIcons.plus,
                      onTap: _busy == null ? _addBlockedIp : null,
                    ),
                  ],
                ),
                blockedAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CupertinoActivityIndicator()),
                  ),
                  error: (error, _) => AppEmptyState(
                    icon: TablerIcons.ban,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () => ref.invalidate(
                      baotaSysSafeBlockedIpsProvider(widget.serverId),
                    ),
                  ),
                  data: (ips) => ips.isEmpty
                      ? PanelListCard(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              l10n.baota_syssafeNoBlockedIps,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.secondaryLabel(context),
                              ),
                            ),
                          ),
                        )
                      : Column(
                          children: [
                            for (final ip in ips)
                              PanelListCard(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  10,
                                  10,
                                  10,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            ip.address,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.label(context),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _formatEnd(ip.end).isEmpty
                                                ? l10n
                                                      .baota_syssafeManualUnblock
                                                : _formatEnd(ip.end),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: AppColors.secondaryLabel(
                                                context,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    BaotaPluginActionButton(
                                      label: l10n.baota_syssafeUnblock,
                                      onTap: _busy != null
                                          ? null
                                          : () => _runAction(
                                              'unblock:${ip.address}',
                                              (api) =>
                                                  api.removeBlockedIp(ip.address),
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
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.label(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// 异常进程白名单管理。
class BaotaSysSafeProcessPage extends ConsumerStatefulWidget {
  const BaotaSysSafeProcessPage({
    super.key,
    required this.serverId,
    required this.item,
  });

  final int serverId;
  final BaotaSysSafeItem item;

  @override
  ConsumerState<BaotaSysSafeProcessPage> createState() =>
      _BaotaSysSafeProcessPageState();
}

class _BaotaSysSafeProcessPageState
    extends ConsumerState<BaotaSysSafeProcessPage> {
  String? _busy;

  Future<BaotaSysSafeApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaSysSafeApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(baotaSysSafeProcessWhiteProvider(widget.serverId));
  }

  Future<void> _runAction(
    String busyKey,
    Future<void> Function(BaotaSysSafeApi api) action,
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

  Future<void> _add() async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    final saved = await showActionSheet<bool>(
      context: context,
      builder: (_) => PanelFormSheet(
        title: l10n.baota_syssafeProcessWhite,
        icon: TablerIcons.plus,
        fields: [
          PanelFormField(
            controller: controller,
            label: l10n.baota_syssafeProcessWhite,
            placeholder: l10n.baota_syssafeAddProcessHint,
            autofocus: true,
          ),
        ],
        submitLabel: l10n.baota_pluginAdd,
        onSubmit: () async {
          final name = controller.text.trim();
          if (name.isEmpty) return false;
          final api = await _api();
          await api.addProcessWhite(name);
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaSysSafeProcessWhiteProvider(widget.serverId));
    return FrostedScaffold(
      title: widget.item.name.isEmpty
          ? l10n.baota_syssafeProcessWhite
          : widget.item.name,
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
                itemCount: 3,
                itemHeight: 56,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.list,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (names) => SliverList.list(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.baota_syssafeProcessWhite,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.label(context),
                          ),
                        ),
                      ),
                      BaotaPluginActionButton(
                        label: l10n.baota_pluginAdd,
                        icon: TablerIcons.plus,
                        filled: true,
                        onTap: _busy == null ? _add : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (names.isEmpty)
                    PanelListCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          l10n.baota_syssafeNoProcessWhite,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    )
                  else
                    for (final name in names)
                      PanelListCard(
                        padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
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
                                  : () => _runAction(
                                      'remove:$name',
                                      (api) => api.removeProcessWhite(name),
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
