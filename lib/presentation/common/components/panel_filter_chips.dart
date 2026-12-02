import 'package:flutter/cupertino.dart';

import '../../../core/theme/app_theme.dart';

/// 面板列表顶部的一个筛选项（名称 + 数量 + 主题色）。
class PanelFilterOption {
  const PanelFilterOption({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;
}

/// 面板列表顶部统一的分段筛选条。
///
/// 1Panel 网站页与宝塔站点页共用：三枚等宽胶囊，选中时使用对应的
/// 状态色淡底，未选中时使用次级背景。
class PanelFilterChips extends StatelessWidget {
  const PanelFilterChips({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 10),
  });

  final List<PanelFilterOption> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _FilterChip(
                option: options[i],
                selected: selectedIndex == i,
                onTap: () => onChanged(i),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final PanelFilterOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = option.color;
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.13)
              : AppColors.secondaryBackground(context).withValues(alpha: 0.52),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.28)
                : AppColors.separator(context).withValues(alpha: 0.12),
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                option.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? color : AppColors.secondaryLabel(context),
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '${option.count}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? color : AppColors.tertiaryLabel(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
