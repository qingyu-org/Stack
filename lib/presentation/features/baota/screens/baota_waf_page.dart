import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_waf_dtos.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/skeleton_item.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';
import 'baota_waf_logs_page.dart';
import 'baota_waf_settings_page.dart';

/// 宝塔 Nginx 防火墙（企业版/专业版常见）只读概览。
///
/// 未安装插件或面板版本不支持时，入口由 [baotaWafAvailableProvider] 隐藏，
/// 不会出现空白页面。
class BaotaWafPage extends ConsumerWidget {
  const BaotaWafPage({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(baotaWafProvider(serverId));
    return FrostedScaffold(
      title: l10n.baota_wafTitle,
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: () => ref.invalidate(baotaWafProvider(serverId)),
          ),
          FrostedMenuItem(
            text: l10n.baota_wafSettingsTitle,
            icon: TablerIcons.settings,
            action: () => Navigator.of(context).push(
              CupertinoPageRoute<void>(
                builder: (_) => BaotaWafSettingsPage(serverId: serverId),
              ),
            ),
          ),
          FrostedMenuItem(
            text: l10n.baota_wafAllLogs,
            icon: TablerIcons.list,
            action: () => Navigator.of(context).push(
              CupertinoPageRoute<void>(
                builder: (_) => BaotaWafLogsPage(serverId: serverId),
              ),
            ),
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
              loading: () => const SliverToBoxAdapter(child: _Loading()),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.alert_triangle,
                    title: l10n.baota_loadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () => ref.invalidate(baotaWafProvider(serverId)),
                  ),
                ),
              ),
              data: (waf) {
                if (waf == null) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 48),
                      child: AppEmptyState(
                        icon: TablerIcons.shield_off,
                        title: l10n.baota_wafUnavailable,
                        subtitle: l10n.baota_wafUnavailableHint,
                      ),
                    ),
                  );
                }
                return SliverList.list(
                  children: [
                    _StatusCard(waf: waf),
                    const SizedBox(height: 10),
                    _RuleCard(waf: waf),
                    const SizedBox(height: 10),
                    _LogCard(
                      waf: waf,
                      onViewAll: () => Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => BaotaWafLogsPage(serverId: serverId),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 24),
      child: Column(
        children: [
          SkeletonItem(width: double.infinity, height: 92, borderRadius: 14),
          SizedBox(height: 10),
          SkeletonItem(width: double.infinity, height: 160, borderRadius: 14),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.waf});

  final BaotaWafOverview waf;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: CupertinoColors.systemGreen
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              TablerIcons.shield_check,
              size: 23,
              color: CupertinoColors.systemGreen.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_wafTitle,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  l10n.baota_wafBlocks(waf.totalBlocks),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          StatusPill(
            label: waf.enabled ? l10n.baota_wafOn : l10n.baota_wafOff,
            active: waf.enabled,
          ),
        ],
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({required this.waf});

  final BaotaWafOverview waf;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rules = waf.activeRules.isEmpty ? waf.rules.take(6) : waf.activeRules;
    if (rules.isEmpty) return const SizedBox.shrink();
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.baota_wafRules,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.label(context),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final rule in rules)
                _RuleChip(name: rule.name, value: rule.value),
            ],
          ),
        ],
      ),
    );
  }
}

class _RuleChip extends StatelessWidget {
  const _RuleChip({required this.name, required this.value});

  final String name;
  final int value;

  @override
  Widget build(BuildContext context) {
    final color = value > 0
        ? CupertinoColors.systemOrange.resolveFrom(context)
        : AppColors.secondaryLabel(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$name · $value',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.waf, required this.onViewAll});

  final BaotaWafOverview waf;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (waf.logs.isEmpty) {
      return PanelListCard(
        padding: const EdgeInsets.all(14),
        child: Text(
          l10n.baota_wafNoLogs,
          style: TextStyle(
            fontSize: 12,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      );
    }
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                l10n.baota_wafRecentLogs,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                ),
              ),
              const Spacer(),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                minimumSize: Size.zero,
                onPressed: onViewAll,
                child: Text(
                  l10n.baota_wafAllLogs,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final log in waf.logs) _LogRow(log: log),
        ],
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.log});

  final BaotaWafLog log;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            TablerIcons.shield_x,
            size: 15,
            color: CupertinoColors.systemRed.resolveFrom(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.uri.isEmpty ? '—' : log.uri,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    log.time,
                    if (log.ip.isNotEmpty) log.ip,
                    if (log.location.isNotEmpty) log.location,
                    if (log.rule.isNotEmpty) log.rule,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.tertiaryLabel(context),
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
