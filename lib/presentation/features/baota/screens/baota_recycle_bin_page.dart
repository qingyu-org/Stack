import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_file_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/app_empty_state.dart';
import '../providers/baota_providers.dart';

/// 宝塔文件回收站：查看已删除文件并从原路径恢复。
class BaotaRecycleBinPage extends ConsumerStatefulWidget {
  const BaotaRecycleBinPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaRecycleBinPage> createState() =>
      _BaotaRecycleBinPageState();
}

class _BaotaRecycleBinPageState extends ConsumerState<BaotaRecycleBinPage> {
  final Set<String> _busy = {};

  Future<BaotaFileApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaFileApi(client);
  }

  void _refresh() {
    ref.invalidate(baotaRecycleBinProvider(widget.serverId));
  }

  Future<void> _toggle(bool enabled) async {
    final current = ref
        .read(baotaRecycleBinProvider(widget.serverId))
        .valueOrNull
        ?.enabled;
    if (current == enabled) return;
    final l10n = context.l10n;
    try {
      // 面板的 Recycle_bin 是切换语义；调用前已确认目标状态不同。
      await (await _api()).toggleRecycleBin();
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      _refresh();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    }
  }

  Future<void> _clear() async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_recycleClear,
      content: l10n.baota_recycleClearConfirm,
      icon: TablerIcons.trash,
      confirmText: l10n.baota_recycleClear,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await (await _api()).clearRecycleBin();
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_recycleCleared);
      _refresh();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    }
  }

  Future<void> _restore(BaotaRecycleItem item) async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_recycleRestore,
      content: l10n.baota_recycleRestoreConfirm(item.name),
      icon: TablerIcons.restore,
      confirmText: l10n.baota_recycleRestore,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy.add(item.rname));
    try {
      await (await _api()).restoreRecycleItem(item.rname);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_recycleRestored);
      _refresh();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(item.rname));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaRecycleBinProvider(widget.serverId));
    final enabled = async.valueOrNull?.enabled;
    return FrostedScaffold(
      title: l10n.baota_recycleBin,
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          if (enabled != null)
            FrostedMenuItem(
              text: enabled
                  ? l10n.baota_recycleDisable
                  : l10n.baota_recycleEnable,
              icon: enabled ? TablerIcons.recycle_off : TablerIcons.recycle,
              action: () => _toggle(!enabled),
            ),
          if (enabled == true)
            FrostedMenuItem(
              text: l10n.baota_recycleClear,
              icon: TablerIcons.trash,
              action: _clear,
            ),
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
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
            sliver: async.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 4,
                itemHeight: 72,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.recycle,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (bin) => SliverList.list(
                children: [
                  if (bin.enabled != null)
                    _StatusCard(enabled: bin.enabled!, onChanged: _toggle),
                  if (bin.items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: AppEmptyState(
                        icon: TablerIcons.recycle,
                        title: l10n.baota_recycleEmpty,
                      ),
                    )
                  else
                    for (final item in bin.items)
                      _RecycleCard(
                        item: item,
                        busy: _busy.contains(item.rname),
                        onRestore: () => _restore(item),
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

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.enabled, required this.onChanged});

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PanelListCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        child: Row(
          children: [
            Icon(
              TablerIcons.recycle,
              size: 18,
              color: enabled
                  ? CupertinoColors.systemGreen.resolveFrom(context)
                  : AppColors.tertiaryLabel(context),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                enabled
                    ? l10n.baota_recycleEnabled
                    : l10n.baota_recycleDisabled,
                style: TextStyle(fontSize: 13, color: AppColors.label(context)),
              ),
            ),
            CupertinoSwitch(value: enabled, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _RecycleCard extends StatelessWidget {
  const _RecycleCard({
    required this.item,
    required this.busy,
    required this.onRestore,
  });

  final BaotaRecycleItem item;
  final bool busy;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final color = CupertinoColors.systemOrange.resolveFrom(context);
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
            child: Icon(
              item.isDirectory ? TablerIcons.folder : TablerIcons.file,
              size: 19,
              color: color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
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
                  item.originalPath,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (item.deletedAt != null) _formatTime(item.deletedAt!),
                    if (!item.isDirectory) _formatSize(item.size),
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size.square(34),
              onPressed: onRestore,
              child: Icon(
                TablerIcons.restore,
                size: 18,
                color: CupertinoColors.activeBlue.resolveFrom(context),
              ),
            ),
        ],
      ),
    );
  }
}

String _formatTime(DateTime value) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)} '
      '${two(value.hour)}:${two(value.minute)}';
}

String _formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
