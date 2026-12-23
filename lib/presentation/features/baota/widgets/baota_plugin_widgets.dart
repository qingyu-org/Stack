import 'package:flutter/cupertino.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../common/components/panel_list_card.dart';

class BaotaPluginMetric {
  const BaotaPluginMetric(this.label, this.value);

  final String label;
  final String value;
}

/// 插件页面里两列排布的关键指标卡片。
class BaotaPluginMetricGrid extends StatelessWidget {
  const BaotaPluginMetricGrid({super.key, required this.metrics});

  final List<BaotaPluginMetric> metrics;

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: width,
                child: PanelListCard(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        metric.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        metric.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.label(context),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class BaotaPluginSectionTitle extends StatelessWidget {
  const BaotaPluginSectionTitle({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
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

class BaotaPluginActionButton extends StatelessWidget {
  const BaotaPluginActionButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.filled = false,
    this.destructive = false,
    this.loading = false,
    this.compact = true,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool filled;
  final bool destructive;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = destructive
        ? CupertinoColors.systemRed.resolveFrom(context)
        : CupertinoColors.activeBlue.resolveFrom(context);
    final enabled = onTap != null && !loading;
    return CupertinoButton(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 11 : 14,
        vertical: compact ? 6 : 9,
      ),
      minimumSize: Size.zero,
      color: filled ? accent.withValues(alpha: enabled ? 1 : 0.4) : null,
      borderRadius: BorderRadius.circular(9),
      onPressed: enabled ? onTap : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading) ...[
            SizedBox(
              width: 11,
              height: 11,
              child: CupertinoActivityIndicator(
                radius: 5.5,
                color: filled
                    ? CupertinoColors.white
                    : AppColors.secondaryLabel(context),
              ),
            ),
            const SizedBox(width: 5),
          ] else if (icon != null) ...[
            Icon(
              icon,
              size: compact ? 14 : 16,
              color: filled
                  ? CupertinoColors.white.withValues(alpha: enabled ? 1 : 0.7)
                  : accent.withValues(alpha: enabled ? 1 : 0.45),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 12 : 13,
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
