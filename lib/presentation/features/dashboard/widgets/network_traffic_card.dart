import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatter.dart';
import '../../../../domain/entities/dashboard.dart';
import '../../../common/components/info_panel.dart';
import '../../../common/components/skeleton_item.dart';

class DashboardNetworkTrafficCard extends StatelessWidget {
  const DashboardNetworkTrafficCard({
    super.key,
    required this.current,
    this.loading = false,
  });

  final DashboardCurrent current;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return InfoPanel(
      title: l10n.dashboard_networkTrafficTitle,
      icon: TablerIcons.activity,
      iconColor: CupertinoColors.activeBlue.resolveFrom(context),
      compact: true,
      child: Row(
        children: [
          Expanded(
            child: _TrafficStat(
              label: l10n.dashboard_trafficUp,
              value: Formatter.adaptiveBytes(current.netBytesSent),
              icon: TablerIcons.arrow_up_right,
              color: CupertinoColors.systemGreen.resolveFrom(context),
              loading: loading,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _TrafficStat(
              label: l10n.dashboard_trafficDown,
              value: Formatter.adaptiveBytes(current.netBytesRecv),
              icon: TablerIcons.arrow_down_left,
              color: CupertinoColors.systemBlue.resolveFrom(context),
              loading: loading,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrafficStat extends StatelessWidget {
  const _TrafficStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.loading = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.secondaryLabel(context),
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              if (loading)
                const SkeletonItem.text(width: 56, height: 13)
              else
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.label(context),
                    height: 1.15,
                    letterSpacing: -0.2,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
