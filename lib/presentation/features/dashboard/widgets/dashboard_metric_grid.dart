import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatter.dart';
import '../../../../domain/entities/dashboard.dart';
import '../../../common/components/skeleton_item.dart';
import '../models/speed_point.dart';

/// 面板偶尔会返回 `NaN`/`Infinity`（例如总容量为 0 时）。这类值直接
/// `toStringAsFixed` 会在界面上显示成 `NaN%`，并且传给绘图路径后可能
/// 让整块卡片画不出来，所以统一按「未知」展示。
String _percentText(double value) {
  if (!value.isFinite) return '--';
  return '${value.clamp(0.0, 100.0).toStringAsFixed(0)}%';
}

String _decimalText(double value) {
  if (!value.isFinite) return '--';
  return value.toStringAsFixed(1);
}

/// 概览关键指标四宫格：CPU / 内存 / 磁盘 / 网络。
///
/// 每张卡片等高，包含当前值、用量说明与 60 秒趋势线；缺失数据用 `--`
/// 表示，不会把未知值显示成 0%。
class DashboardMetricGrid extends StatelessWidget {
  const DashboardMetricGrid({
    super.key,
    required this.base,
    required this.current,
    required this.disk,
    required this.cpuHistory,
    required this.memoryHistory,
    required this.downloadSpeed,
    required this.uploadSpeed,
    this.loading = false,
  });

  final DashboardBase base;
  final DashboardCurrent current;
  final DiskUsage? disk;
  final List<SpeedPoint> cpuHistory;
  final List<SpeedPoint> memoryHistory;
  final double downloadSpeed;
  final double uploadSpeed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MetricTile(
                  icon: TablerIcons.cpu,
                  label: 'CPU',
                  color: CupertinoColors.systemGreen.resolveFrom(context),
                  value: loading ? null : _percentText(current.cpuUsedPercent),
                  subtitle: loading
                      ? ''
                      : '${_decimalText(current.cpuUsed)} / '
                            '${base.cpuLogicalCores > 0 ? base.cpuLogicalCores : current.cpuTotal} '
                            'Cores',
                  history: cpuHistory,
                  loading: loading,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  icon: TablerIcons.device_sd_card,
                  label: context.l10n.dashboard_metricMemory,
                  color: CupertinoColors.systemPurple.resolveFrom(context),
                  value: loading
                      ? null
                      : _percentText(current.memoryUsedPercent),
                  subtitle: loading
                      ? ''
                      : '${Formatter.adaptiveBytes(current.memoryUsed)} / '
                            '${Formatter.adaptiveBytes(current.memoryTotal)}',
                  history: memoryHistory,
                  loading: loading,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MetricTile(
                  icon: TablerIcons.database,
                  label: context.l10n.dashboard_metricDisk,
                  color: disk == null
                      ? CupertinoColors.systemBlue.resolveFrom(context)
                      : _usageColor(context, disk!.usedPercent),
                  value: loading
                      ? null
                      : (disk == null ? '--' : _percentText(disk!.usedPercent)),
                  subtitle: loading
                      ? ''
                      : (disk == null
                            ? '--'
                            : '${Formatter.adaptiveBytes(disk!.used)} / '
                                  '${Formatter.adaptiveBytes(disk!.total)}'),
                  progress: loading || disk == null
                      ? null
                      : (disk!.usedPercent.isFinite
                            ? (disk!.usedPercent / 100).clamp(0.0, 1.0)
                            : null),
                  loading: loading,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  icon: TablerIcons.arrows_exchange,
                  label: context.l10n.dashboard_metricNetwork,
                  color: CupertinoColors.activeBlue.resolveFrom(context),
                  value: loading ? null : Formatter.speed(downloadSpeed),
                  subtitle: loading
                      ? ''
                      : context.l10n.dashboard_metricNetworkUp(
                          Formatter.speed(uploadSpeed),
                        ),
                  progress: null,
                  loading: loading,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static Color _usageColor(BuildContext context, double percent) {
    if (!percent.isFinite) {
      return CupertinoColors.systemBlue.resolveFrom(context);
    }
    if (percent >= 85) return CupertinoColors.systemRed.resolveFrom(context);
    if (percent >= 60) return CupertinoColors.systemOrange.resolveFrom(context);
    return CupertinoColors.systemBlue.resolveFrom(context);
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.value,
    required this.subtitle,
    this.history = const [],
    this.progress,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final String? value;
  final String subtitle;
  final List<SpeedPoint> history;
  final double? progress;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 11),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: CupertinoColors.black.withValues(
              alpha: isDark ? 0.16 : 0.035,
            ),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (loading || value == null)
            const SkeletonItem.text(width: 64, height: 22)
          else
            Text(
              value!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                color: AppColors.label(context),
                height: 1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          const SizedBox(height: 5),
          if (loading)
            const SkeletonItem.text(width: 90, height: 10)
          else
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: AppColors.tertiaryLabel(context),
                height: 1.1,
              ),
            ),
          const SizedBox(height: 9),
          SizedBox(
            height: 26,
            child: loading
                ? const SkeletonItem(width: double.infinity, height: 26)
                : _MetricSparkline(
                    history: history,
                    color: color,
                    progress: progress,
                  ),
          ),
        ],
      ),
    );
  }
}

class _MetricSparkline extends StatelessWidget {
  const _MetricSparkline({
    required this.history,
    required this.color,
    required this.progress,
  });

  final List<SpeedPoint> history;
  final Color color;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _SparklinePainter(
        history: history,
        color: color,
        progress: progress,
        gridColor: AppColors.separator(context).withValues(alpha: 0.08),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({
    required this.history,
    required this.color,
    required this.progress,
    required this.gridColor,
  });

  final List<SpeedPoint> history;
  final Color color;
  final double? progress;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    // 极端布局（无界宽度或尚未测量）下不做任何绘制，避免把 Infinity
    // 交给渐变/Skia 后整块区域画不出来。
    if (!size.width.isFinite || size.width <= 0) return;
    if (!size.height.isFinite || size.height <= 0) return;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      gridPaint,
    );

    final progressValue = progress;
    if (progressValue != null && progressValue.isFinite) {
      final barPaint = Paint()
        ..color = color.withValues(alpha: 0.16)
        ..style = PaintingStyle.fill;
      final fillPaint = Paint()..color = color;
      final radius = size.height / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, size.height / 2 - 2.5, size.width, 5),
        const Radius.circular(4),
      );
      canvas.drawRRect(rect, barPaint);
      final drawWidth = size.width * progressValue.clamp(0.0, 1.0);
      if (drawWidth > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, size.height / 2 - 2.5, drawWidth, 5),
            Radius.circular(radius),
          ),
          fillPaint,
        );
      }
      return;
    }

    if (history.length < 2) {
      final y = size.height / 2;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = color.withValues(alpha: 0.22)
          ..strokeWidth = 1.5,
      );
      return;
    }

    // 非有限值（NaN/Infinity）会让坐标变成 NaN，整条曲线画不出来；
    // 这里按 0 处理，只影响趋势形状，不影响当前值展示。
    final values = [
      for (final point in history) point.value.isFinite ? point.value : 0.0,
    ];
    final maxValue = values.fold<double>(1, math.max);
    final minValue = values.fold<double>(0, math.min);
    final span = math.max(1.0, maxValue - minValue);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final normalized = (values[i] - minValue) / span;
      final y = size.height - 2 - normalized * (size.height - 4);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.18), color.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.history != history ||
        oldDelegate.color != color ||
        oldDelegate.progress != progress;
  }
}
