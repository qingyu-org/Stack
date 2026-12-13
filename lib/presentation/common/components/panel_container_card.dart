import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/theme/app_theme.dart';
import 'panel_list_card.dart';
import 'status_pill.dart';
import 'thin_divider.dart';

/// 容器卡片中的一行附加信息（Compose 项目、端口、状态说明等）。
class PanelContainerMeta {
  const PanelContainerMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;
}

/// 面板容器卡片的统一骨架。
///
/// 宝塔的 `/btdocker` 与 SSH 的 `docker ps` 返回结构不同，但卡片只需要
/// 名称、镜像、状态和附加信息；底部操作区通过 [footer] 由各模块提供，
/// 这样两边不会再各自维护一套圆角、间距和状态胶囊。
class PanelContainerCard extends StatelessWidget {
  const PanelContainerCard({
    super.key,
    required this.name,
    required this.image,
    required this.statusLabel,
    required this.active,
    required this.statusColor,
    this.icon = TablerIcons.box,
    this.meta = const [],
    this.footer,
    this.busy = false,
    this.onTap,
  });

  final String name;
  final String image;
  final String statusLabel;

  /// `true` 运行、`false` 停止、`null` 未知。
  final bool? active;
  final Color statusColor;
  final IconData icon;
  final List<PanelContainerMeta> meta;
  final Widget? footer;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final header = Row(
      children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 21, color: statusColor),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.label(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    image.isEmpty ? '—' : image,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusPill(
              label: statusLabel,
              active: active,
              activeColor: statusColor,
              inactiveColor: statusColor,
            ),
        if (onTap != null) ...[
          const SizedBox(width: 2),
          Icon(
            TablerIcons.chevron_right,
            size: 16,
            color: AppColors.tertiaryLabel(context),
          ),
        ],
      ],
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onTap == null)
          header
        else
          GestureDetector(
            // 仅头部响应“打开详情”，底部操作按钮不参与手势竞争。
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: header,
          ),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: 9),
          for (final item in meta) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  item.icon,
                  size: 14,
                  color: AppColors.tertiaryLabel(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
          ],
        ],
        if (footer != null) ...[
          const SizedBox(height: 7),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(child: CupertinoActivityIndicator(radius: 8)),
            )
          else ...[
            const ThinDivider(indent: 0),
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ],
    );

    return PanelListCard(
      padding: const EdgeInsets.all(13),
      child: content,
    );
  }
}
