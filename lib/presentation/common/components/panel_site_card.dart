import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/theme/app_theme.dart';
import 'panel_list_card.dart';
import 'status_pill.dart';

/// 面板网站/站点卡片的统一骨架。
///
/// 1Panel 与宝塔的站点字段不同，但列表卡片应保持同样的信息层级：
/// 域名 + 类型/路径 + 状态 + 附加标签。调用方只提供文案和状态，
/// 圆角、间距、状态胶囊由这里统一。
class PanelSiteCard extends StatelessWidget {
  const PanelSiteCard({
    super.key,
    required this.name,
    required this.subtitle,
    required this.statusLabel,
    required this.active,
    required this.statusColor,
    this.icon = TablerIcons.world_www,
    this.tags = const [],
    this.remark = '',
    this.trailing,
    this.onTap,
  });

  final String name;
  final String subtitle;

  /// `true` 运行、`false` 停止、`null` 未知。
  final bool? active;
  final String statusLabel;
  final Color statusColor;
  final IconData icon;

  /// 类型、域名数、SSL 等短标签。
  final List<String> tags;
  final String remark;

  /// 右侧操作按钮（启停、更多菜单）。
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PanelListCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 19, color: statusColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle.isEmpty ? '—' : subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(
                      label: statusLabel,
                      active: active,
                      activeColor: statusColor,
                      inactiveColor: statusColor,
                    ),
                    for (final tag in tags) _SiteTag(text: tag),
                  ],
                ),
                if (remark.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    remark,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

class _SiteTag extends StatelessWidget {
  const _SiteTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w500,
        color: AppColors.tertiaryLabel(context),
      ),
    );
  }
}
