import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_ssh_security_api.dart';
import '../../../../data/dto/baota/baota_security_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';

/// 宝塔 SSH 管理：密码 / 公钥 / Root 登录方式与安全基线检测。
class BaotaSshPage extends ConsumerStatefulWidget {
  const BaotaSshPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaSshPage> createState() => _BaotaSshPageState();
}

class _BaotaSshPageState extends ConsumerState<BaotaSshPage> {
  String? _busy;

  Future<BaotaSshSecurityApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaSshSecurityApi(client);
  }

  Future<void> _run(
    String busyKey,
    Future<void> Function(BaotaSshSecurityApi api) action,
  ) async {
    if (_busy != null) return;
    setState(() => _busy = busyKey);
    try {
      await action(await _api());
      if (!mounted) return;
      ref.invalidate(baotaSshConfigProvider(widget.serverId));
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaSshConfigProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_sshTitle,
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
                    icon: TablerIcons.terminal_2,
                    title: l10n.baota_sshLoadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () =>
                        ref.invalidate(baotaSshConfigProvider(widget.serverId)),
                  ),
                ),
              ),
              data: (config) => SliverList.list(
                children: [
                  _ConfigCard(
                    config: config,
                    busy: _busy,
                    onTogglePassword: (value) =>
                        _run('password', (api) => api.setPasswordLogin(value)),
                    onPickRoot: () => _pickRootLogin(config),
                  ),
                  const SizedBox(height: 16),
                  _ScanCard(serverId: widget.serverId),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickRootLogin(BaotaSshConfig config) async {
    final l10n = context.l10n;
    // 面板返回的标签可能是面板语言（常见为中文），界面语言优先。
    // 只展示面板实际支持的四种取值，并用本地语言解释差异；不再直接
    // 使用面板返回的「yes - 可密码和密钥登录」这类混合文案。
    final types = <String, String>{
      'yes': l10n.baota_sshRootLoginPasswordAndKey,
      'no': l10n.baota_sshRootLoginNo,
      'without-password': l10n.baota_sshRootLoginKeyOnly,
      'forced-commands-only': l10n.baota_sshRootLoginForcedCommands,
    };
    // 兼容面板新增的取值：保留但不覆盖已知项。
    for (final entry in config.rootLoginTypes.entries) {
      types.putIfAbsent(entry.key, () => entry.value);
    }
    final selected = await showCupertinoModalPopup<String>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(l10n.baota_sshRootLogin),
        actions: [
          for (final entry in types.entries)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(sheetContext).pop(entry.key),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: Text(entry.value)),
                  if (entry.key == config.rootLoginType) ...[
                    const SizedBox(width: 6),
                    const Icon(CupertinoIcons.check_mark, size: 16),
                  ],
                ],
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(l10n.common_cancel),
        ),
      ),
    );
    if (selected == null || selected == config.rootLoginType) return;
    await _run('root', (api) => api.setRootLogin(selected));
  }
}

class _ConfigCard extends StatelessWidget {
  const _ConfigCard({
    required this.config,
    required this.busy,
    required this.onTogglePassword,
    required this.onPickRoot,
  });

  final BaotaSshConfig config;
  final String? busy;
  final ValueChanged<bool> onTogglePassword;
  final VoidCallback onPickRoot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          SizedBox(
            height: 48,
            child: Row(
              children: [
                Icon(
                  TablerIcons.password,
                  size: 17,
                  color: AppColors.secondaryLabel(context),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.baota_sshPasswordLogin,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
                if (busy == 'password')
                  const CupertinoActivityIndicator(radius: 8)
                else
                  CupertinoSwitch(
                    value: config.passwordLogin,
                    onChanged: onTogglePassword,
                  ),
              ],
            ),
          ),
          const _CardDivider(),
          SizedBox(
            height: 48,
            child: Row(
              children: [
                Icon(
                  TablerIcons.key,
                  size: 17,
                  color: AppColors.secondaryLabel(context),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.baota_sshPubkeyLogin,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
                StatusPill(
                  label: config.pubkeyLogin
                      ? l10n.baota_enabled
                      : l10n.baota_disabled,
                  active: config.pubkeyLogin,
                ),
              ],
            ),
          ),
          const _CardDivider(),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 10),
            onPressed: busy == 'root' ? null : onPickRoot,
            child: Row(
              children: [
                Icon(
                  TablerIcons.user_shield,
                  size: 17,
                  color: AppColors.secondaryLabel(context),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.baota_sshRootLogin,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
                if (busy == 'root')
                  const CupertinoActivityIndicator(radius: 8)
                else ...[
                  Text(
                    _rootLabel(context, config),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    TablerIcons.chevron_right,
                    size: 16,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _rootLabel(BuildContext context, BaotaSshConfig config) {
    return switch (config.rootLoginType) {
      'yes' => context.l10n.baota_sshRootLoginPasswordAndKey,
      'no' => context.l10n.baota_sshRootLoginNo,
      'without-password' => context.l10n.baota_sshRootLoginKeyOnly,
      'forced-commands-only' => context.l10n.baota_sshRootLoginForcedCommands,
      final type =>
        config.rootLoginTypes[type]?.trim().isNotEmpty == true
            ? config.rootLoginTypes[type]!
            : type,
    };
  }
}

class _ScanCard extends ConsumerWidget {
  const _ScanCard({required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(baotaSshScanProvider(serverId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.baota_sshScan,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.tertiaryLabel(context),
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                onPressed: async.isLoading
                    ? null
                    : () => ref.invalidate(baotaSshScanProvider(serverId)),
                child: async.isLoading
                    ? const CupertinoActivityIndicator(radius: 7)
                    : Text(
                        l10n.baota_sshScanRun,
                        style: const TextStyle(fontSize: 12),
                      ),
              ),
            ],
          ),
        ),
        if (async.hasError)
          PanelListCard(
            child: Text(
              '${async.error}',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          )
        else if (async.valueOrNull == null)
          const PanelListSkeletonBlock(itemCount: 3, itemHeight: 60)
        else if (async.requireValue.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: AppEmptyState(
              icon: TablerIcons.clipboard_check,
              title: l10n.baota_sshScanEmpty,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            ),
          )
        else
          for (final item in async.requireValue) _ScanItemCard(item: item),
      ],
    );
  }
}

class _ScanItemCard extends StatelessWidget {
  const _ScanItemCard({required this.item});

  final BaotaSshScanItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final safe = item.repaired;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            safe ? TablerIcons.circle_check_filled : TablerIcons.alert_triangle,
            size: 18,
            color: safe
                ? CupertinoColors.systemGreen.resolveFrom(context)
                : CupertinoColors.systemOrange.resolveFrom(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    StatusPill(
                      label: safe
                          ? l10n.baota_sshScanPassed
                          : l10n.baota_sshScanRisk,
                      active: safe,
                    ),
                  ],
                ),
                if (item.harm.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.harm,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
                if (item.suggestion.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.suggestion,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      color: AppColors.separator(context).withValues(alpha: 0.2),
    );
  }
}
