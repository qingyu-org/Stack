import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

/// 环形下载进度条。
///
/// [progress] 取值 0.0–1.0；为 null 时显示不确定进度的旋转指示器。
class DownloadProgressRing extends StatelessWidget {
  const DownloadProgressRing({
    super.key,
    required this.progress,
    this.size = 32,
    this.strokeWidth = 3,
    this.color,
    this.showPercentage = true,
  });

  final double? progress;
  final double size;
  final double strokeWidth;
  final Color? color;
  final bool showPercentage;

  @override
  Widget build(BuildContext context) {
    final resolvedColor =
        color ?? CupertinoColors.activeBlue.resolveFrom(context);
    final value = progress?.clamp(0.0, 1.0).toDouble();
    if (value == null) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(child: CupertinoActivityIndicator(radius: size * 0.32)),
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _DownloadRingPainter(
              progress: value,
              color: resolvedColor,
              strokeWidth: strokeWidth,
            ),
          ),
          if (showPercentage)
            Padding(
              padding: EdgeInsets.all(strokeWidth + 1),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${(value * 100).round()}%',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: size * 0.28,
                    fontWeight: FontWeight.w700,
                    color: resolvedColor,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DownloadRingPainter extends CustomPainter {
  const _DownloadRingPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);
    if (progress <= 0) return;

    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(_DownloadRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}
