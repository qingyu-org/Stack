import 'package:flutter/cupertino.dart';

import '../../../core/theme/app_theme.dart';

/// 面板功能页里通用的一行卡片容器。
///
/// 宝塔、SSH 等模块的站点/容器/计划任务卡片都使用相同的圆角、描边和
/// 背景，集中在这里避免各页面各写一套导致视觉不一致。
class PanelListCard extends StatelessWidget {
  const PanelListCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(12),
    this.margin = const EdgeInsets.only(bottom: 10),
    this.borderRadius = 14,
    this.backgroundAlpha = 0.58,
    this.borderAlpha = 0.14,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final double backgroundAlpha;
  final double borderAlpha;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(
          context,
        ).withValues(alpha: backgroundAlpha),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: borderAlpha),
          width: 0.5,
        ),
      ),
      child: child,
    );
    if (onTap == null) return content;
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: content,
    );
  }
}
