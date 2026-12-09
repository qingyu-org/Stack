import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_firewall_api.dart';
import '../../../../data/dto/baota/baota_security_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';

/// 宝塔系统防火墙：放行端口、SSH / Ping 开关与 SSH 端口。
///
/// 面板的 `GetList` 在当前版本不可用，端口规则改由 `/data` 的 firewall
/// 表读取；所有写操作完成后统一刷新页面数据。
class BaotaFirewallPage extends ConsumerStatefulWidget {
  const BaotaFirewallPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaFirewallPage> createState() => _BaotaFirewallPageState();
}

class _BaotaFirewallPageState extends ConsumerState<BaotaFirewallPage> {
  String? _busy;
  bool _showIpRules = false;

  Future<BaotaFirewallApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaFirewallApi(client);
  }

  Future<void> _run(
    String busyKey,
    Future<void> Function(BaotaFirewallApi api) action, {
    String? successMessage,
  }) async {
    if (_busy != null) return;
    setState(() => _busy = busyKey);
    try {
      await action(await _api());
      if (!mounted) return;
      ref.invalidate(baotaFirewallProvider(widget.serverId));
      if (successMessage != null) {
        showAppSuccessToast(successMessage);
      }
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
    final async = ref.watch(baotaFirewallProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_firewallTitle,
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          FrostedMenuItem(
            text: l10n.baota_firewallAddPort,
            icon: TablerIcons.plus,
            action: _addPort,
          ),
          FrostedMenuItem(
            text: l10n.baota_firewallAddIp,
            icon: TablerIcons.world,
            action: _addIpRule,
          ),
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: () =>
                ref.invalidate(baotaFirewallProvider(widget.serverId)),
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
                itemHeight: 64,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.shield_x,
                    title: l10n.baota_firewallLoadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () =>
                        ref.invalidate(baotaFirewallProvider(widget.serverId)),
                  ),
                ),
              ),
              data: (snapshot) => SliverList.list(
                children: [
                  _StatusCard(
                    status: snapshot.status,
                    busy: _busy,
                    onToggleFirewall: (value) => _run(
                      'firewall',
                      (api) => api.setFirewallEnabled(
                        value,
                        current: snapshot.status.firewallEnabled,
                      ),
                    ),
                    onToggleSsh: (value) =>
                        _run('ssh', (api) => api.setSshEnabled(value)),
                    onTogglePing: (value) =>
                        _run('ping', (api) => api.setPingEnabled(value)),
                    onEditPort: () => _editSshPort(snapshot.status.sshPort),
                  ),
                  const SizedBox(height: 16),
                  CupertinoSlidingSegmentedControl<bool>(
                    groupValue: _showIpRules,
                    onValueChanged: (value) {
                      if (value == null) return;
                      setState(() => _showIpRules = value);
                    },
                    children: {
                      false: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(l10n.baota_firewallPortRules),
                      ),
                      true: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(l10n.baota_firewallIpRules),
                      ),
                    },
                  ),
                  const SizedBox(height: 14),
                  _SectionLabel(
                    text:
                        '${_showIpRules ? l10n.baota_firewallIpRules : l10n.baota_firewallRules}'
                        ' · ${_filteredRules(snapshot.rules).length}',
                  ),
                  if (_filteredRules(snapshot.rules).isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 28),
                      child: AppEmptyState(
                        icon: TablerIcons.shield_off,
                        title: l10n.baota_firewallEmpty,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 20,
                        ),
                      ),
                    )
                  else
                    for (final rule in _filteredRules(snapshot.rules))
                      _RuleCard(
                        rule: rule,
                        busy: _busy == 'rule-${rule.id}',
                        onDelete: () => _deleteRule(rule),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addPort() async {
    final l10n = context.l10n;
    final portController = TextEditingController();
    final remarkController = TextEditingController();
    bool? result;
    try {
      result = await showCupertinoDialog<bool>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(l10n.baota_firewallAddPort),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CupertinoTextField(
                  controller: portController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  placeholder: l10n.baota_firewallPortPlaceholder,
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 12,
                  ),
                ),
                const SizedBox(height: 8),
                CupertinoTextField(
                  controller: remarkController,
                  placeholder: l10n.baota_firewallRemark,
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 12,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.common_cancel),
            ),
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.common_confirm),
            ),
          ],
        ),
      );
      if (result != true) return;
      final port = portController.text.trim();
      if (!_isValidPort(port)) {
        if (!mounted) return;
        showAppErrorToast(l10n.baota_firewallPortInvalid);
        return;
      }
      await _run(
        'add',
        (api) => api.addPort(port: port, remark: remarkController.text.trim()),
        successMessage: l10n.common_saved,
      );
    } finally {
      portController.dispose();
      remarkController.dispose();
    }
  }

  Future<void> _editSshPort(int currentPort) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: '$currentPort');
    String? result;
    try {
      result = await showCupertinoDialog<String>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(l10n.baota_firewallSshPort),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: CupertinoTextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              placeholder: l10n.baota_firewallPortPlaceholder,
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.common_cancel),
            ),
            CupertinoDialogAction(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(l10n.common_confirm),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
    if (result == null) return;
    final port = int.tryParse(result);
    if (port == null || port < 1 || port > 65535) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_firewallPortInvalid);
      return;
    }
    if (port == currentPort) return;
    await _run(
      'ssh-port',
      (api) => api.setSshPort(port),
      successMessage: l10n.common_saved,
    );
  }

  List<BaotaFirewallRule> _filteredRules(List<BaotaFirewallRule> rules) {
    return rules.where((rule) => rule.isIpRule == _showIpRules).toList();
  }

  Future<void> _addIpRule() async {
    final l10n = context.l10n;
    final ipController = TextEditingController();
    final remarkController = TextEditingController();
    var allow = true;
    bool? result;
    try {
      result = await showCupertinoDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => CupertinoAlertDialog(
            title: Text(l10n.baota_firewallAddIp),
            content: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CupertinoTextField(
                    controller: ipController,
                    autofocus: true,
                    placeholder: l10n.baota_firewallIpPlaceholder,
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 12,
                    ),
                  ),
                  const SizedBox(height: 10),
                  CupertinoSlidingSegmentedControl<bool>(
                    groupValue: allow,
                    onValueChanged: (value) {
                      if (value == null) return;
                      setDialogState(() => allow = value);
                    },
                    children: {
                      true: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        child: Text(l10n.baota_firewallAllow),
                      ),
                      false: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        child: Text(l10n.baota_firewallDeny),
                      ),
                    },
                  ),
                  const SizedBox(height: 10),
                  CupertinoTextField(
                    controller: remarkController,
                    placeholder: l10n.baota_firewallRemark,
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 12,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.common_cancel),
              ),
              CupertinoDialogAction(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.common_confirm),
              ),
            ],
          ),
        ),
      );
      if (result != true) return;
      final ip = ipController.text.trim();
      if (!_isValidIp(ip)) {
        if (!mounted) return;
        showAppErrorToast(l10n.baota_firewallIpInvalid);
        return;
      }
      await _run(
        'add-ip',
        (api) => api.addIpRule(
          ip: ip,
          remark: remarkController.text.trim(),
          allow: allow,
        ),
        successMessage: l10n.common_saved,
      );
    } finally {
      ipController.dispose();
      remarkController.dispose();
    }
  }

  static bool _isValidIp(String value) {
    if (value.isEmpty) return false;
    if (!value.contains('.') && !value.contains(':')) return false;
    return RegExp(r'^[0-9a-fA-F:./\s]+$').hasMatch(value);
  }

  Future<void> _deleteRule(BaotaFirewallRule rule) async {
    final l10n = context.l10n;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(l10n.baota_firewallDeleteRule),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            l10n.baota_firewallDeleteConfirm(rule.port),
            textAlign: TextAlign.center,
          ),
        ),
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
    if (confirmed != true) return;
    await _run(
      'rule-${rule.id}',
      (api) => api.deleteRule(
        id: rule.id,
        port: rule.port,
        isIp: rule.isIpRule,
        allowed: rule.allowed,
      ),
      successMessage: l10n.common_saved,
    );
  }

  /// 允许单个端口、端口段、逗号列表，以及面板支持的 IP / IPv6 规则。
  static bool _isValidPort(String value) {
    if (value.isEmpty) return false;
    if (!RegExp(r'\d').hasMatch(value)) return false;
    return RegExp(r'^[0-9a-fA-F:.,\-\s]+$').hasMatch(value);
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.status,
    required this.busy,
    required this.onToggleFirewall,
    required this.onToggleSsh,
    required this.onTogglePing,
    required this.onEditPort,
  });

  final BaotaFirewallStatus status;
  final String? busy;
  final ValueChanged<bool> onToggleFirewall;
  final ValueChanged<bool> onToggleSsh;
  final ValueChanged<bool> onTogglePing;
  final VoidCallback onEditPort;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          _SwitchRow(
            icon: TablerIcons.shield_check,
            label: l10n.baota_firewallEnabled,
            value: status.firewallEnabled,
            busy: busy == 'firewall',
            onChanged: onToggleFirewall,
          ),
          const _CardDivider(),
          _SwitchRow(
            icon: TablerIcons.terminal_2,
            label: l10n.baota_firewallSsh,
            value: status.sshEnabled,
            busy: busy == 'ssh',
            onChanged: onToggleSsh,
          ),
          const _CardDivider(),
          _SwitchRow(
            icon: TablerIcons.world,
            label: l10n.baota_firewallPing,
            value: status.pingEnabled,
            busy: busy == 'ping',
            onChanged: onTogglePing,
          ),
          const _CardDivider(),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 10),
            onPressed: onEditPort,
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
                    l10n.baota_firewallSshPort,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
                Text(
                  '${status.sshPort}',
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
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.busy,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final bool value;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.secondaryLabel(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 14, color: AppColors.label(context)),
            ),
          ),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            CupertinoSwitch(value: value, onChanged: onChanged),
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

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.rule,
    required this.busy,
    required this.onDelete,
  });

  final BaotaFirewallRule rule;
  final bool busy;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      onTap: busy ? null : onDelete,
      padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: (rule.allowed
                      ? CupertinoColors.systemGreen
                      : CupertinoColors.systemRed)
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              rule.isIpRule ? TablerIcons.world : TablerIcons.plug_connected,
              size: 18,
              color: (rule.allowed
                      ? CupertinoColors.systemGreen
                      : CupertinoColors.systemRed)
                  .resolveFrom(context),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        rule.port,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    if (rule.isIpRule) ...[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: (rule.allowed
                                  ? CupertinoColors.systemGreen
                                  : CupertinoColors.systemRed)
                              .resolveFrom(context)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          rule.allowed
                              ? l10n.baota_firewallAllow
                              : l10n.baota_firewallDeny,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: (rule.allowed
                                    ? CupertinoColors.systemGreen
                                    : CupertinoColors.systemRed)
                                .resolveFrom(context),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (rule.remark.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    rule.remark,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
                if (rule.addTime.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    rule.addTime,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            Text(
              l10n.baota_firewallDeleteRule,
              style: TextStyle(
                fontSize: 12,
                color: CupertinoColors.systemRed.resolveFrom(context),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.tertiaryLabel(context),
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
