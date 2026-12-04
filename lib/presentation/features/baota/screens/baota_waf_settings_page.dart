import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/generated/app_localizations.dart';
import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_waf_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/skeleton_item.dart';
import '../providers/baota_providers.dart';

/// Nginx 防火墙设置：总开关、日志开关和规则开关。
///
/// 宝塔的规则开关接口是“切换”语义，仓库层会先读当前配置再决定是否请求，
/// 这里只负责展示与串行化操作，避免重复点击导致状态反转。
class BaotaWafSettingsPage extends ConsumerStatefulWidget {
  const BaotaWafSettingsPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaWafSettingsPage> createState() =>
      _BaotaWafSettingsPageState();
}

class _BaotaWafSettingsPageState extends ConsumerState<BaotaWafSettingsPage> {
  final Set<String> _busy = {};

  Future<void> _run(String key, Future<void> Function() action) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    try {
      await action();
      if (!mounted) return;
      showAppSuccessToast(context.l10n.baota_wafSettingsSaved);
      ref.invalidate(baotaWafConfigProvider(widget.serverId));
      ref.invalidate(baotaWafProvider(widget.serverId));
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _setStatus(BaotaWafRuleSetting rule) async {
    final l10n = context.l10n;
    final value = await showCupertinoModalPopup<int>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(l10n.baota_wafStatusCode),
        actions: [
          for (final code in const [200, 403, 444])
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(context, code),
              child: Text('$code'),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.common_cancel),
        ),
      ),
    );
    if (value == null || !mounted) return;
    await _run('status:${rule.key}', () async {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.setWafRuleStatus(rule.key, value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaWafConfigProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_wafSettingsTitle,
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
              loading: () => const SliverToBoxAdapter(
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
                      height: 240,
                      borderRadius: 14,
                    ),
                  ],
                ),
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.alert_triangle,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () =>
                        ref.invalidate(baotaWafConfigProvider(widget.serverId)),
                  ),
                ),
              ),
              data: (config) => SliverList.list(
                children: [
                  _GlobalCard(
                    config: config,
                    busy: _busy.contains('global'),
                    onChanged: (value) => _run('global', () async {
                      final repo = await ref.read(
                        baotaRepositoryProvider(widget.serverId).future,
                      );
                      await repo.setWafEnabled(value);
                    }),
                    logBusy: _busy.contains('log'),
                    onLogChanged: (value) => _run('log', () async {
                      final repo = await ref.read(
                        baotaRepositoryProvider(widget.serverId).future,
                      );
                      await repo.setWafLogEnabled(value);
                    }),
                  ),
                  const SizedBox(height: 10),
                  PanelListCard(
                    padding: const EdgeInsets.fromLTRB(14, 13, 14, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.baota_wafRuleGroup,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.label(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.baota_wafRuleGroupHint,
                          style: TextStyle(
                            fontSize: 10.5,
                            height: 1.35,
                            color: AppColors.tertiaryLabel(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final rule in config.rules)
                          _RuleRow(
                            rule: rule,
                            title: _ruleLabel(l10n, rule.key),
                            busy: _busy.contains('rule:${rule.key}'),
                            onChanged: (value) =>
                                _run('rule:${rule.key}', () async {
                                  final repo = await ref.read(
                                    baotaRepositoryProvider(
                                      widget.serverId,
                                    ).future,
                                  );
                                  await repo.setWafRuleEnabled(rule.key, value);
                                }),
                            onStatusTap: rule.statusCode == null
                                ? null
                                : () => _setStatus(rule),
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

  static String _ruleLabel(AppLocalizations l10n, String key) {
    return switch (key) {
      'scan' => l10n.baota_wafRuleScan,
      'cc' => l10n.baota_wafRuleCc,
      'user-agent' => l10n.baota_wafRuleUserAgent,
      'get' => l10n.baota_wafRuleGet,
      'post' => l10n.baota_wafRulePost,
      'cookie' => l10n.baota_wafRuleCookie,
      'other' => l10n.baota_wafRuleOther,
      'drop_abroad' => l10n.baota_wafRuleDropAbroad,
      'drop_china' => l10n.baota_wafRuleDropChina,
      'sql_injection' => l10n.baota_wafRuleSql,
      'xss_injection' => l10n.baota_wafRuleXss,
      'rce_injection' => l10n.baota_wafRuleRce,
      'file_upload' => l10n.baota_wafRuleUpload,
      'other_rule' => l10n.baota_wafRuleOtherRule,
      _ => key,
    };
  }
}

class _GlobalCard extends StatelessWidget {
  const _GlobalCard({
    required this.config,
    required this.busy,
    required this.onChanged,
    required this.logBusy,
    required this.onLogChanged,
  });

  final BaotaWafConfig config;
  final bool busy;
  final ValueChanged<bool> onChanged;
  final bool logBusy;
  final ValueChanged<bool> onLogChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        children: [
          _SwitchRow(
            icon: TablerIcons.shield_check,
            color: CupertinoColors.systemGreen.resolveFrom(context),
            title: l10n.baota_wafGlobalSwitch,
            subtitle: config.enabled ? l10n.baota_wafOn : l10n.baota_wafOff,
            value: config.enabled,
            busy: busy,
            onChanged: onChanged,
          ),
          Container(
            height: 1,
            color: AppColors.separator(context).withValues(alpha: 0.1),
          ),
          _SwitchRow(
            icon: TablerIcons.file_text,
            color: CupertinoColors.systemIndigo.resolveFrom(context),
            title: l10n.baota_wafLogSwitch,
            subtitle: l10n.baota_wafLogSwitchHint,
            value: config.logEnabled,
            busy: logBusy,
            onChanged: onLogChanged,
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.busy,
    required this.onChanged,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool value;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.3,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ],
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

class _RuleRow extends StatelessWidget {
  const _RuleRow({
    required this.rule,
    required this.title,
    required this.busy,
    required this.onChanged,
    required this.onStatusTap,
  });

  final BaotaWafRuleSetting rule;
  final String title;
  final bool busy;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onStatusTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.label(context),
                  ),
                ),
                if (rule.description.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    rule.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (rule.statusCode != null)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              minimumSize: Size.zero,
              color: AppColors.tertiaryBackground(
                context,
              ).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(7),
              onPressed: onStatusTap,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${rule.statusCode}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    CupertinoIcons.chevron_down,
                    size: 8,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ],
              ),
            ),
          const SizedBox(width: 6),
          if (busy)
            const SizedBox(
              width: 44,
              child: Center(child: CupertinoActivityIndicator(radius: 7)),
            )
          else
            CupertinoSwitch(value: rule.enabled, onChanged: onChanged),
        ],
      ),
    );
  }
}
