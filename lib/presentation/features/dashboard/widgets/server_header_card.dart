import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/dashboard.dart';
import '../../../../domain/entities/server.dart';
import '../../../common/components/panel_badge.dart';
import '../../../common/components/skeleton_item.dart';
import '../../../common/components/thin_divider.dart';
import '../../server_detail/providers/active_server_provider.dart';
import '../../servers/widgets/server_card_masking.dart';
import '../../servers/widgets/server_ip_visibility.dart';
import '../utils/dashboard_display_helpers.dart';

class DashboardServerHeaderCard extends ConsumerWidget {
  const DashboardServerHeaderCard({
    super.key,
    required this.base,
    required this.current,
    required this.lastFetchMs,
    this.displayName,
    this.server,
    this.updatedAt,
    this.loading = false,
  });

  final DashboardBase base;
  final DashboardCurrent current;
  final int lastFetchMs;
  final String? displayName;
  final Server? server;
  final DateTime? updatedAt;
  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final distro = firstNotEmpty(base.prettyDistro, base.os);
    final overrideType = ref.watch(activePanelTypeProvider);
    final badgePanelType = overrideType ?? server?.panelType;
    final showIp = ref.watch(serverIpVisibleAllProvider);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.12),
          width: 0.5,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              if (loading)
                const SkeletonItem(width: 34, height: 34, isCircle: true)
              else
                _OsBadge(base: base),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (loading)
                      const SkeletonItem.text(width: 110, height: 15)
                    else
                      MaskedAddressText(
                        text: (displayName != null && displayName!.isNotEmpty)
                            ? displayName!
                            : (base.hostname.isEmpty
                                  ? l10n.dashboard_serverFallback
                                  : base.hostname),
                        hidden: !showIp,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.label(context),
                          letterSpacing: -0.3,
                          height: 1.15,
                        ),
                      ),
                    const SizedBox(height: 2),
                    if (loading)
                      const SkeletonItem.text(width: 76, height: 11)
                    else
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              distro,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                                color: AppColors.secondaryLabel(context),
                                height: 1.15,
                              ),
                            ),
                          ),
                          if (server != null && badgePanelType != null) ...[
                            const SizedBox(width: 6),
                            PanelBadge(
                              panelType: badgePanelType!,
                              edition: server!.effectiveEditionFor(
                                badgePanelType!,
                              ),
                              compact: true,
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (loading)
                const SkeletonItem(width: 58, height: 20, borderRadius: 6)
              else
                _StatusPill(ms: lastFetchMs),
            ],
          ),
          const SizedBox(height: 8),
          const ThinDivider(),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _HeaderMetric(
                label: l10n.dashboard_uptime,
                value: formatDashboardUptime(current.uptimeSeconds, l10n),
                icon: TablerIcons.clock,
                loading: loading,
              ),
              _HeaderMetric(
                label: l10n.dashboard_load,
                value:
                    '${current.load1.toStringAsFixed(2)}/${current.load5.toStringAsFixed(2)}/${current.load15.toStringAsFixed(2)}',
                icon: TablerIcons.activity,
                alignment: CrossAxisAlignment.center,
                loading: loading,
              ),
              _HeaderMetric(
                label: l10n.dashboard_processes,
                value: '${current.procs}',
                icon: TablerIcons.cpu,
                alignment: CrossAxisAlignment.center,
                loading: loading,
              ),
              _HeaderMetric(
                label: l10n.dashboard_arch,
                value: base.kernelArch.isEmpty ? '--' : base.kernelArch,
                icon: TablerIcons.binary,
                alignment: CrossAxisAlignment.end,
                loading: loading,
              ),
            ],
          ),
          if (!loading &&
              (server?.panelVersion.isNotEmpty == true ||
                  base.ipV4Addr.isNotEmpty ||
                  updatedAt != null)) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                if (base.ipV4Addr.isNotEmpty)
                  _MetaText(
                    icon: TablerIcons.network,
                    text: showIp ? base.ipV4Addr : '•••.•••.•••.•••',
                  ),
                if (server?.panelVersion.isNotEmpty == true) ...[
                  if (base.ipV4Addr.isNotEmpty) const SizedBox(width: 8),
                  _MetaText(
                    icon: TablerIcons.tag,
                    text: 'v${server!.panelVersion}',
                  ),
                ],
                const Spacer(),
                if (updatedAt != null)
                  Text(
                    l10n.dashboard_lastUpdated(_timeText(updatedAt!)),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _timeText(DateTime time) {
    final local = time.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    final s = local.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class _MetaText extends StatelessWidget {
  const _MetaText({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 10, color: AppColors.tertiaryLabel(context)),
        const SizedBox(width: 3),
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

class _HeaderMetric extends StatelessWidget {
  const _HeaderMetric({
    required this.label,
    required this.value,
    required this.icon,
    this.alignment = CrossAxisAlignment.start,
    this.loading = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final CrossAxisAlignment alignment;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 9,
              color: AppColors.secondaryLabel(context).withValues(alpha: 0.6),
            ),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w500,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        if (loading)
          const SkeletonItem.text(width: 46, height: 12)
        else
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.label(context),
              height: 1.2,
            ),
          ),
      ],
    );
  }
}

class _OsBadge extends StatelessWidget {
  const _OsBadge({required this.base});

  final DashboardBase base;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.background(context),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: CupertinoColors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            spreadRadius: 0,
          ),
        ],
      ),
      child: SvgPicture.asset(dashboardOsAsset(base), fit: BoxFit.contain),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.ms});

  final int ms;

  @override
  Widget build(BuildContext context) {
    final isSlow = ms > 500;
    final color = isSlow
        ? CupertinoColors.systemOrange.resolveFrom(context)
        : CupertinoColors.systemGreen.resolveFrom(context);

    return Container(
      width: 58,
      height: 20,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.1), width: 0.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(TablerIcons.activity_heartbeat, size: 10, color: color),
          const SizedBox(width: 2),
          Text(
            '${ms}ms',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
              height: 1,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}
