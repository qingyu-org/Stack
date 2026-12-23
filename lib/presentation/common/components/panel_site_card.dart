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
    this.onNameTap,
    this.onSubtitleTap,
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

  /// 点击名称（通常是域名）执行的动作，例如在浏览器中打开站点。
  final VoidCallback? onNameTap;

  /// 点击路径执行的动作，例如直接进入站点目录。
  final VoidCallback? onSubtitleTap;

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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: onNameTap == null
                          ? Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.label(context),
                              ),
                            )
                          : CupertinoButton(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 20),
                              alignment: Alignment.centerLeft,
                              onPressed: onNameTap,
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.label(context),
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 6),
                    StatusPill(
                      label: statusLabel,
                      active: active,
                      activeColor: statusColor,
                      inactiveColor: statusColor,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                if (onSubtitleTap == null)
                  Text(
                    subtitle.isEmpty ? '—' : subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.secondaryLabel(context),
                    ),
                  )
                else
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 18),
                    alignment: Alignment.centerLeft,
                    onPressed: onSubtitleTap,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            subtitle.isEmpty ? '—' : subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: CupertinoColors.systemOrange
                                  .resolveFrom(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          CupertinoIcons.chevron_right,
                          size: 9,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ],
                    ),
                  ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [for (final tag in tags) _SiteTag(text: tag)],
                  ),
                ],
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
