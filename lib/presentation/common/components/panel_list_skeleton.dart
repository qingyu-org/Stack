import 'package:flutter/cupertino.dart';

import 'skeleton_item.dart';

/// 面板列表页统一的加载骨架。
///
/// 1Panel、宝塔和 SSH 的站点、容器、数据库等列表卡片尺寸接近，加载时
/// 用同一组圆角骨架占位，避免有的页面是纯灰块、有的页面是跳动的细条。
class PanelListSkeleton extends StatelessWidget {
  const PanelListSkeleton({
    super.key,
    this.itemCount = 4,
    this.itemHeight = 78,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.fromLTRB(10, 8, 10, 32),
    this.spacing = 8,
  });

  final int itemCount;
  final double itemHeight;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      itemCount: itemCount,
      itemBuilder: (_, _) => Padding(
        padding: EdgeInsets.only(bottom: spacing),
        child: SkeletonItem(
          width: double.infinity,
          height: itemHeight,
          borderRadius: borderRadius,
        ),
      ),
    );
  }
}

/// 带顶部筛选条的面板列表骨架（站点页使用）。
class PanelFilteredListSkeleton extends StatelessWidget {
  const PanelFilteredListSkeleton({
    super.key,
    this.chipCount = 3,
    this.itemCount = 4,
    this.itemHeight = 118,
  });

  final int chipCount;
  final int itemCount;
  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
      children: [
        Row(
          children: [
            for (var i = 0; i < chipCount; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              const Expanded(
                child: SkeletonItem(
                  width: double.infinity,
                  height: 34,
                  borderRadius: 10,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < itemCount; i++) ...[
          SkeletonItem(
            width: double.infinity,
            height: itemHeight,
            borderRadius: 14,
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// 列表骨架的 Sliver 版本，用于 `CustomScrollView` 内部。
///
/// 直接把 [PanelListSkeleton]（ListView）塞进 SliverToBoxAdapter 会得到
/// 无界高度；这里改为 SliverList，加载态和数据态可以共用同一个滚动视图。
class PanelListSkeletonSliver extends StatelessWidget {
  const PanelListSkeletonSliver({
    super.key,
    this.itemCount = 4,
    this.itemHeight = 78,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.fromLTRB(10, 8, 10, 32),
    this.spacing = 8,
  });

  final int itemCount;
  final double itemHeight;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: padding,
      sliver: SliverList.list(
        children: [
          for (var i = 0; i < itemCount; i++)
            Padding(
              padding: EdgeInsets.only(bottom: spacing),
              child: SkeletonItem(
                width: double.infinity,
                height: itemHeight,
                borderRadius: borderRadius,
              ),
            ),
        ],
      ),
    );
  }
}

/// 列表骨架的非滚动版本，用于 Column / SliverToBoxAdapter 等无界高度场景。
class PanelListSkeletonBlock extends StatelessWidget {
  const PanelListSkeletonBlock({
    super.key,
    this.itemCount = 4,
    this.itemHeight = 78,
    this.borderRadius = 14,
    this.spacing = 8,
  });

  final int itemCount;
  final double itemHeight;
  final double borderRadius;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < itemCount; i++)
          Padding(
            padding: EdgeInsets.only(bottom: spacing),
            child: SkeletonItem(
              width: double.infinity,
              height: itemHeight,
              borderRadius: borderRadius,
            ),
          ),
      ],
    );
  }
}
