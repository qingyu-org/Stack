import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format_utils.dart';
import '../../../../data/dto/baota/baota_total_modern_dtos.dart';

class BaotaPluginMetric {
  const BaotaPluginMetric(this.label, this.value, {this.compare});

  final String label;
  final String value;

  /// 环比（今日相对昨日）；为空时不显示。
  final BaotaTotalModernCompare? compare;
}

/// 插件页面里的指标色板：整页指标轮换高亮用的统一色相。
///
/// 所有插件页共用同一组色相，避免每个页面各挑一种颜色。
class BaotaPluginPalette {
  static Color acceptor(BuildContext context) =>
      CupertinoColors.systemTeal.resolveFrom(context);
  static Color visitor(BuildContext context) =>
      CupertinoColors.activeBlue.resolveFrom(context);
  static Color network(BuildContext context) =>
      CupertinoColors.systemIndigo.resolveFrom(context);
  static Color climb(BuildContext context) =>
      CupertinoColors.systemGreen.resolveFrom(context);
  static Color warning(BuildContext context) =>
      CupertinoColors.systemOrange.resolveFrom(context);
  static Color danger(BuildContext context) =>
      CupertinoColors.systemRed.resolveFrom(context);

  /// 指标轮换用的 8 色，深色/浅色模式各自解析。
  static Color of(BuildContext context, int index) {
    const roles = [
      CupertinoColors.systemTeal,
      CupertinoColors.activeBlue,
      CupertinoColors.systemIndigo,
      CupertinoColors.systemPurple,
      CupertinoColors.systemOrange,
      CupertinoColors.systemGreen,
      CupertinoColors.systemPink,
      CupertinoColors.systemYellow,
    ];
    return roles[index % roles.length].resolveFrom(context);
  }
}

/// 指标面板底纹渐变：左上是面板强调色的淡淡一笔，向右下淡出。
BoxDecoration baotaPanelDecoration(BuildContext context, {Color? accent}) {
  final tint = accent ?? BaotaPluginPalette.acceptor(context);
  return BoxDecoration(
    color: AppColors.secondaryBackground(context),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(
      color: AppColors.separator(context).withValues(alpha: 0.14),
      width: 0.5,
    ),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [tint.withValues(alpha: 0.055), const Color(0x00000000)],
      stops: const [0, 0.6],
    ),
  );
}

/// 指标面板的通用容器：白色底纹 + 强调色渐变。
class BaotaPluginPanel extends StatelessWidget {
  const BaotaPluginPanel({
    super.key,
    required this.child,
    this.accent,
    this.padding = const EdgeInsets.fromLTRB(14, 14, 14, 14),
    this.margin = const EdgeInsets.only(bottom: 10),
  });

  final Widget child;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final tint = accent ?? BaotaPluginPalette.acceptor(context);
    return Container(
      margin: margin,
      padding: padding,
      decoration: baotaPanelDecoration(context, accent: tint),
      child: child,
    );
  }
}

/// 把计数压短：小于 1 万原样显示，再往上用 `1.2万` / `3.5亿`。
String baotaFormatCount(num value) {
  final rounded = value.round();
  if (rounded >= 0 && rounded < 10000) return '$rounded';
  final magnitude = value.abs();
  String scaled(double v, String suffix) {
    final text = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}$suffix';
  }

  final sign = value < 0 ? '-' : '';
  if (magnitude >= 100000000) {
    return '$sign${scaled(magnitude / 100000000, '亿')}';
  }
  if (magnitude >= 10000) return '$sign${scaled(magnitude / 10000, '万')}';
  return '$sign${magnitude.round()}';
}

/// 插件页面里两列排布的关键指标卡片。
class BaotaPluginMetricGrid extends StatelessWidget {
  const BaotaPluginMetricGrid({super.key, required this.metrics, this.accent});

  final List<BaotaPluginMetric> metrics;

  /// 指标面板底纹的强调色；为空时使用统一的青色。
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) return const SizedBox.shrink();
    final tint = accent ?? BaotaPluginPalette.acceptor(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        const perRow = 2;
        final rows = (metrics.length / perRow).ceil();
        const height = 92.0;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: baotaPanelDecoration(context, accent: tint),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              SizedBox(
                height: height * rows,
                child: Column(
                  children: [
                    for (var row = 0; row < rows; row++)
                      SizedBox(
                        height: height,
                        child: Row(
                          children: [
                            for (var column = 0; column < perRow; column++)
                              Expanded(
                                child: row * perRow + column < metrics.length
                                    ? _MetricTile(
                                        metric: metrics[row * perRow + column],
                                        accent: BaotaPluginPalette.of(
                                          context,
                                          row * perRow + column,
                                        ),
                                        row: row,
                                        column: column,
                                      )
                                    : const SizedBox.shrink(),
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
      },
    );
  }
}

/// 指标网格中的一格：没有自己的底色，只靠一根竖分隔线区分。
class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.metric,
    required this.accent,
    required this.row,
    required this.column,
  });

  final BaotaPluginMetric metric;
  final Color accent;
  final int row;
  final int column;

  @override
  Widget build(BuildContext context) {
    final compare = metric.compare;
    final rule = AppColors.separator(context).withValues(alpha: 0.14);
    // 竖分隔线压左半格，所以左列多留 4px，两列内容宽度保持一致。
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        column > 0 ? 18 : 14,
        row > 0 ? 18 : 10,
        12,
        10,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 18,
                  height: 3,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    metric.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                metric.value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  letterSpacing: -0.4,
                  color: AppColors.label(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (compare != null) ...[
              const SizedBox(height: 5),
              _CompareLabel(compare: compare),
            ],
          ],
        ),
      ),
    );
    return Container(
      foregroundDecoration: BoxDecoration(
        border: Border(
          top: row > 0 ? BorderSide(color: rule, width: 0.5) : BorderSide.none,
          left: column > 0
              ? BorderSide(color: rule, width: 0.5)
              : BorderSide.none,
        ),
      ),
      child: content,
    );
  }
}

/// 插件页顶部提示条：用来解释版本不匹配、接口待接入这类状态。
class BaotaPluginHintCard extends StatelessWidget {
  const BaotaPluginHintCard({
    super.key,
    required this.text,
    this.icon = TablerIcons.alert_triangle,
    this.accent,
  });

  final String text;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? CupertinoColors.systemOrange.resolveFrom(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.18), width: 0.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 指标卡右下角的环比：上涨绿、下跌红、持平灰。
class _CompareLabel extends StatelessWidget {
  const _CompareLabel({required this.compare});

  final BaotaTotalModernCompare compare;

  @override
  Widget build(BuildContext context) {
    final trend = compare.trend.trim().toLowerCase();
    final color = switch (trend) {
      'up' => BaotaPluginPalette.climb(context),
      'down' => BaotaPluginPalette.danger(context),
      _ => AppColors.tertiaryLabel(context),
    };
    final icon = switch (trend) {
      'up' => TablerIcons.arrow_up_right,
      'down' => TablerIcons.arrow_down_right,
      _ => TablerIcons.equal,
    };
    final percent = compare.percent;
    final sign = percent > 0 ? '+' : '';
    // 列里是通栏宽度，这里必须显式撑满，否则行宽按内容算会溢出。
    return Row(
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 2),
        Text(
          '$sign${percent.toStringAsFixed(1)}%',
          maxLines: 1,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            context.l10n.baota_totalYesterday,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ),
      ],
    );
  }
}

class BaotaPluginSectionTitle extends StatelessWidget {
  const BaotaPluginSectionTitle({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 9),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 13,
            decoration: BoxDecoration(
              color: BaotaPluginPalette.acceptor(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.label(context),
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// 每页日报表格的一行。
class BaotaPluginDailyRow {
  const BaotaPluginDailyRow({required this.date, required this.metrics});

  final String date;
  final BaotaTotalModernMetrics metrics;
}

/// 按天的日报表：日期 + PV + 请求 + 流量，带 PV 对比条。
class BaotaPluginDailyTable extends StatelessWidget {
  const BaotaPluginDailyTable({super.key, required this.days, this.emptyText});

  final List<BaotaPluginDailyRow> days;
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (days.isEmpty) {
      return BaotaPluginPanel(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(
            emptyText ?? l10n.baota_totalNoTraffic,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ),
      );
    }
    final peak = days.fold<int>(0, (max, day) => math.max(max, day.metrics.pv));
    final accent = BaotaPluginPalette.acceptor(context);
    return BaotaPluginPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Column(
        children: [
          _DailyHeader(),
          for (var i = 0; i < days.length; i++)
            _DailyRow(
              row: days[i],
              ratio: peak == 0 ? 0 : days[i].metrics.pv / peak,
              accent: accent,
              highlight: i == 0,
            ),
        ],
      ),
    );
  }
}

class _DailyHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: AppColors.tertiaryLabel(context),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(flex: 5, child: Text(l10n.baota_totalDate, style: style)),
          Expanded(
            flex: 4,
            child: Text(
              l10n.baota_totalPv,
              textAlign: TextAlign.right,
              style: style,
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              l10n.baota_totalRequest,
              textAlign: TextAlign.right,
              style: style,
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              l10n.baota_totalTraffic,
              textAlign: TextAlign.right,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyRow extends StatelessWidget {
  const _DailyRow({
    required this.row,
    required this.ratio,
    required this.accent,
    required this.highlight,
  });

  final BaotaPluginDailyRow row;
  final double ratio;
  final Color accent;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final value = TextStyle(
      fontSize: 12,
      fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
      color: AppColors.label(context),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: AppColors.separator(context).withValues(alpha: 0.12),
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    row.date,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                      color: AppColors.label(context),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 26,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: 4,
                          color: AppColors.tertiaryBackground(context),
                        ),
                        FractionallySizedBox(
                          widthFactor: ratio.clamp(0.0, 1.0).toDouble(),
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  accent.withValues(alpha: 0.55),
                                  accent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              baotaFormatCount(row.metrics.pv),
              textAlign: TextAlign.right,
              maxLines: 1,
              style: value,
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              baotaFormatCount(row.metrics.request),
              textAlign: TextAlign.right,
              maxLines: 1,
              style: value,
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              formatBytes(row.metrics.bytes),
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: value,
            ),
          ),
        ],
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
