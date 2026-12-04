import 'dart:ui';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../../../core/localization/l10n_x.dart';
import '../../../../core/performance/performance_mode.dart';
import '../../../../core/theme/app_theme.dart';
import 'overlay_menu_mixin.dart';
import 'package:featherstack/core/utils/app_haptics.dart';

/// 磨砂浮层菜单项数据
class FrostedMenuItem {
  final String text;
  final IconData icon;
  final Widget? iconWidget;
  final Color iconColor;
  final VoidCallback action;
  final bool isDestructive;
  final List<FrostedMenuItem> children;

  const FrostedMenuItem({
    required this.text,
    this.icon = CupertinoIcons.circle,
    this.iconWidget,
    this.iconColor = CupertinoColors.activeBlue,
    required this.action,
    this.isDestructive = false,
    this.children = const [],
  });

  bool get hasSubmenu => children.isNotEmpty;
}

/// 磨砂玻璃风格的 Overlay 浮层菜单按钮
///
/// 与 FrostedHeader 的返回按钮视觉风格一致，
/// 点击后展开磨砂下拉菜单。适合用作 FrostedScaffold 的 trailingBuilder。
class FrostedOverlayMenuButton extends StatefulWidget {
  final String? label;
  final List<FrostedMenuItem> items;
  final bool isDark;
  final bool isOverlapping;
  final bool isActive;

  const FrostedOverlayMenuButton({
    super.key,
    this.label,
    required this.items,
    this.isDark = false,
    this.isOverlapping = false,
    this.isActive = false,
  });

  @override
  State<FrostedOverlayMenuButton> createState() =>
      _FrostedOverlayMenuButtonState();
}

class _FrostedOverlayMenuButtonState extends State<FrostedOverlayMenuButton>
    with SingleTickerProviderStateMixin, OverlayMenuMixin {
  int? _activeSubmenuIndex;
  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _toggleMenu() {
    isOverlayMenuOpen ? _closeMenu() : _openMenu();
  }

  void _openMenu() {
    if (isOverlayMenuOpen || !mounted) return;

    _activeSubmenuIndex = null;

    final renderBox = context.findRenderObject() as RenderBox;
    final size = renderBox.size;
    final offset = renderBox.localToGlobal(Offset.zero);
    final screenSize = MediaQuery.of(context).size;
    final screenWidth = screenSize.width;

    showOverlayMenu(
      contentBuilder: (ctx) {
        // 在浮层内读取，开关变化时浮层也能即时更新。
        final reduceEffects = PerformanceModeScope.of(ctx);
        final menuWidth = math.min(232.0, screenWidth - 24);
        final menuTop = offset.dy + size.height + 12;
        final menuRight = (screenWidth - offset.dx - size.width).clamp(
          8.0,
          screenWidth - menuWidth - 8,
        );
        // 下方空间不足且上方更宽裕时向上展开，避免按钮靠近底部或键盘
        // 弹出时菜单被挤出屏幕。面板内部仍可滚动。
        final spaceBelow = screenSize.height - menuTop - 12;
        final spaceAbove = offset.dy - 12;
        final openAbove = spaceBelow < 200 && spaceAbove > spaceBelow;
        final available = openAbove ? spaceAbove : spaceBelow;
        final maxMenuHeight = math.max(
          120.0,
          math.min(available, screenSize.height * 0.72),
        );

        return [
          Positioned(
            top: openAbove ? null : menuTop,
            bottom: openAbove ? screenSize.height - offset.dy + 12 : null,
            right: menuRight,
            child: FadeTransition(
              opacity: _animationController,
              child: ScaleTransition(
                alignment: openAbove
                    ? Alignment.bottomRight
                    : Alignment.topRight,
                scale: Tween<double>(begin: 0.8, end: 1.0).animate(
                  CurvedAnimation(
                    parent: _animationController,
                    curve: Curves.easeOutBack,
                    reverseCurve: Curves.easeIn,
                  ),
                ),
                child: _buildMenuPanel(
                  widget.items,
                  width: menuWidth,
                  maxHeight: maxMenuHeight,
                  reduceEffects: reduceEffects,
                ),
              ),
            ),
          ),
        ];
      },
      onOverlayBuilt: () {
        setState(() {});
        _animationController.forward();
      },
      dismissBuilder: (ctx, onDismiss) => Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _closeMenu,
        ),
      ),
    );
  }

  void _closeMenu() {
    if (!isOverlayMenuOpen || !mounted) return;

    hideOverlayMenu(animationController: _animationController).then((_) {
      if (mounted) {
        setState(() => _activeSubmenuIndex = null);
      }
    });
  }

  Widget _buildMenuPanel(
    List<FrostedMenuItem> items, {
    double width = 232,
    double maxHeight = 420,
    bool reduceEffects = false,
  }) {
    final panelColor = reduceEffects
        ? (widget.isDark
              ? CupertinoColors.systemBackground.darkColor.withValues(
                  alpha: 0.98,
                )
              : CupertinoColors.systemBackground.color.withValues(alpha: 0.98))
        : (widget.isDark
              ? CupertinoColors.systemBackground.darkColor.withValues(
                  alpha: 0.65,
                )
              : CupertinoColors.systemBackground.color.withValues(alpha: 0.75));

    final panel = SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < items.length; i++) ...[
            _FrostedMenuItemWidget(
              item: items[i],
              isDark: widget.isDark,
              expanded: _activeSubmenuIndex == i,
              onTap: () {
                if (items[i].hasSubmenu) {
                  setState(() {
                    _activeSubmenuIndex = _activeSubmenuIndex == i ? null : i;
                  });
                  rebuildOverlay();
                  return;
                }
                _closeMenu();
                items[i].action();
              },
            ),
            if (items[i].hasSubmenu)
              _InlineSubmenu(
                key: ValueKey('frosted-submenu-$i'),
                item: items[i],
                isDark: widget.isDark,
                expanded: _activeSubmenuIndex == i,
                onSelected: (child) {
                  _closeMenu();
                  child.action();
                },
              ),
            if (i < items.length - 1)
              Container(
                height: 0.5,
                color: widget.isDark
                    ? CupertinoColors.white.withValues(alpha: 0.1)
                    : CupertinoColors.black.withValues(alpha: 0.08),
              ),
          ],
        ],
      ),
    );

    return Container(
      width: width,
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: panelColor,
        border: Border.all(
          color: widget.isDark
              ? CupertinoColors.white.withValues(alpha: 0.15)
              : CupertinoColors.black.withValues(alpha: 0.08),
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: CupertinoColors.black.withValues(
              alpha: widget.isDark ? 0.3 : 0.1,
            ),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: reduceEffects
            ? panel
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: panel,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final glowShadows = widget.isOverlapping
        ? [
            BoxShadow(
              color: widget.isDark
                  ? CupertinoColors.white.withValues(alpha: 0.5)
                  : CupertinoColors.black.withValues(alpha: 0.15),
              blurRadius: 12.0,
            ),
          ]
        : null;

    final reduceEffects = PerformanceModeScope.of(context);
    final containerColor = reduceEffects
        ? (widget.isDark
              ? const Color(0xFF2C2C2E).withValues(alpha: 0.94)
              : CupertinoColors.systemBackground
                    .resolveFrom(context)
                    .withValues(alpha: 0.96))
        : (widget.isDark
              ? CupertinoColors.white.withValues(alpha: 0.15)
              : CupertinoColors.white.withValues(alpha: 0.5));
    final glassSettings = LiquidGlassSettings.figma(
      refraction: 42,
      depth: 26,
      dispersion: 5,
      frost: 1,
      glassColor: widget.isDark
          ? const Color(0xFF2C2C2E).withValues(alpha: 0.42)
          : const Color(0xFFE5E5EA).withValues(alpha: 0.54),
      lightIntensity: 76,
    );
    final isHighlighted = isOverlayMenuOpen || widget.isActive;

    Widget button = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: reduceEffects && isHighlighted
              ? CupertinoColors.activeBlue
                    .resolveFrom(context)
                    .withValues(alpha: 0.6)
              : (widget.isDark
                    ? CupertinoColors.white.withValues(alpha: 0.08)
                    : CupertinoColors.black.withValues(alpha: 0.1)),
          width: 0.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.label ?? context.l10n.common_menu,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.2,
              color: AppColors.label(context),
            ),
          ),
          const SizedBox(width: 4),
          AnimatedRotation(
            turns: isOverlayMenuOpen ? -0.5 : 0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutBack,
            child: Icon(
              CupertinoIcons.chevron_down,
              size: 14,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ],
      ),
    );

    // 流光边框是持续运行的装饰动画，性能模式下直接跳过。
    if (!reduceEffects && isHighlighted) {
      button = button
          .animate(onPlay: (c) => c.repeat())
          .custom(
            duration: 2000.ms,
            builder: (context, value, child) {
              return CustomPaint(
                foregroundPainter: _FlowingBorderPainter(
                  value * 2 * math.pi,
                  widget.isDark,
                ),
                child: child,
              );
            },
          );
    }

    return GestureDetector(
      onTap: () {
        AppHaptics.selectionClick();
        _toggleMenu();
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: glowShadows,
        ),
        child: reduceEffects
            ? button
            : LiquidGlassLayer(
                settings: glassSettings,
                child: AdaptiveGlass.grouped(
                  quality: GlassQuality.premium,
                  shape: const LiquidRoundedRectangle(borderRadius: 18),
                  child: button,
                ),
              ),
      ),
    );
  }
}

/// 一层菜单内的折叠子菜单。
///
/// 子项不再另开浮层，而是在父项下方平滑展开；缩进和一条短引导线让层级
/// 清楚，但视觉上仍然属于同一个面板。高度由外层面板的滚动区域接管。
class _InlineSubmenu extends StatelessWidget {
  const _InlineSubmenu({
    super.key,
    required this.item,
    required this.isDark,
    required this.expanded,
    required this.onSelected,
  });

  final FrostedMenuItem item;
  final bool isDark;
  final bool expanded;
  final ValueChanged<FrostedMenuItem> onSelected;

  @override
  Widget build(BuildContext context) {
    final tint = isDark
        ? CupertinoColors.white.withValues(alpha: 0.035)
        : CupertinoColors.black.withValues(alpha: 0.025);
    final line = isDark
        ? CupertinoColors.white.withValues(alpha: 0.16)
        : CupertinoColors.black.withValues(alpha: 0.1);

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.hardEdge,
      child: !expanded
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 8, 6),
              child: Container(
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: line.withValues(alpha: 0.45),
                    width: 0.5,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < item.children.length; i++) ...[
                      _FrostedMenuItemWidget(
                        item: item.children[i],
                        isDark: isDark,
                        isSubmenu: true,
                        onTap: () => onSelected(item.children[i]),
                      ),
                      if (i < item.children.length - 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 34),
                          child: Container(
                            height: 0.5,
                            color: isDark
                                ? CupertinoColors.white.withValues(alpha: 0.08)
                                : CupertinoColors.black.withValues(alpha: 0.06),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

/// 菜单项组件（带按压状态和触感反馈）
class _FrostedMenuItemWidget extends StatefulWidget {
  final FrostedMenuItem item;
  final bool isDark;
  final bool expanded;
  final bool isSubmenu;
  final VoidCallback onTap;

  const _FrostedMenuItemWidget({
    required this.item,
    required this.isDark,
    this.expanded = false,
    this.isSubmenu = false,
    required this.onTap,
  });

  @override
  State<_FrostedMenuItemWidget> createState() => _FrostedMenuItemWidgetState();
}

class _FrostedMenuItemWidgetState extends State<_FrostedMenuItemWidget> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final defaultColor = widget.isDark
        ? CupertinoColors.white
        : CupertinoColors.black;
    final textColor = widget.item.isDestructive
        ? CupertinoColors.destructiveRed
        : defaultColor;
    final isSubmenu = widget.isSubmenu;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        AppHaptics.lightImpact();
        widget.onTap();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        color: _isPressed
            ? (widget.isDark
                  ? CupertinoColors.white.withValues(alpha: 0.1)
                  : CupertinoColors.black.withValues(alpha: 0.1))
            : widget.expanded
            ? (widget.isDark
                  ? CupertinoColors.white.withValues(alpha: 0.08)
                  : CupertinoColors.black.withValues(alpha: 0.06))
            : const Color(0x00000000),
        padding: EdgeInsets.symmetric(
          horizontal: isSubmenu ? 10 : 14,
          vertical: isSubmenu ? 9 : 11,
        ),
        child: Row(
          children: [
            widget.item.iconWidget ??
                Icon(
                  widget.item.icon,
                  size: isSubmenu ? 16 : 18,
                  color: widget.item.isDestructive
                      ? CupertinoColors.destructiveRed
                      : widget.item.iconColor,
                ),
            SizedBox(width: isSubmenu ? 9 : 12),
            Expanded(
              child: Text(
                widget.item.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isSubmenu ? 14 : 15,
                  fontWeight: widget.item.isDestructive
                      ? FontWeight.w500
                      : FontWeight.w400,
                  color: textColor,
                ),
              ),
            ),
            if (widget.item.hasSubmenu) ...[
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: widget.expanded ? 0.25 : 0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: Icon(
                  CupertinoIcons.chevron_right,
                  size: 13,
                  color: AppColors.tertiaryLabel(
                    context,
                  ).withValues(alpha: 0.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 流光边框绘制器
class _FlowingBorderPainter extends CustomPainter {
  final double rotation;
  final bool isDark;

  _FlowingBorderPainter(this.rotation, this.isDark);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(18),
    ).deflate(0.75);

    final gradient = SweepGradient(
      transform: GradientRotation(rotation),
      colors: [
        const Color(0x00000000),
        isDark ? const Color(0xFF00E5FF) : CupertinoColors.activeBlue,
        isDark ? const Color(0xFFFF007F) : CupertinoColors.activeOrange,
        const Color(0x00000000),
      ],
      stops: const [0.0, 0.4, 0.6, 1.0],
    );

    final paint = Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_FlowingBorderPainter oldDelegate) {
    return rotation != oldDelegate.rotation || isDark != oldDelegate.isDark;
  }
}
