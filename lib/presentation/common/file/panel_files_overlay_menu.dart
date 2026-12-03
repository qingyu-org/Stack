import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../components/frosted_overlay_menu.dart';
import 'panel_files_controller.dart';

/// 文件页右上角的全局菜单（宝塔 / SSH）。
///
/// 与 1Panel 文件管理保持一致：新建文件或文件夹、刷新、上传。页面内的
/// 路径栏保留面包屑和快捷按钮，这里提供同一组操作的入口。
class PanelFilesOverlayMenu extends StatelessWidget {
  const PanelFilesOverlayMenu({
    super.key,
    required this.controller,
    required this.isDark,
    required this.isOverlapping,
    this.extraItems = const [],
  });

  final PanelFilesController controller;
  final bool isDark;
  final bool isOverlapping;

  /// 面板特有的额外菜单项（例如宝塔的回收站）。
  final List<FrostedMenuItem> extraItems;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedOverlayMenuButton(
      label: l10n.serverDetail_menu,
      isDark: isDark,
      isOverlapping: isOverlapping,
      items: [
        FrostedMenuItem(
          text: l10n.serverDetail_new,
          icon: TablerIcons.plus,
          action: () {},
          children: [
            FrostedMenuItem(
              text: l10n.files_createFileTitle,
              icon: TablerIcons.file_plus,
              action: controller.createFile,
            ),
            FrostedMenuItem(
              text: l10n.files_createDirectoryTitle,
              icon: TablerIcons.folder_plus,
              action: controller.createFolder,
            ),
          ],
        ),
        FrostedMenuItem(
          text: l10n.common_refresh,
          icon: TablerIcons.refresh,
          action: controller.refresh,
        ),
        FrostedMenuItem(
          text: l10n.upload_title,
          icon: TablerIcons.cloud_upload,
          action: controller.upload,
        ),
        ...extraItems,
      ],
    );
  }
}

/// 文件页顶部菜单按钮的轻量容器；控制器尚未挂载时保持禁用态。
class PanelFilesMenuTrailing extends StatelessWidget {
  const PanelFilesMenuTrailing({
    super.key,
    required this.controller,
    required this.isDark,
    required this.isOverlapping,
    this.extraItems = const [],
  });

  final PanelFilesController? controller;
  final bool isDark;
  final bool isOverlapping;
  final List<FrostedMenuItem> extraItems;

  @override
  Widget build(BuildContext context) {
    final value = controller;
    if (value == null) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: value,
      builder: (context, _) {
        if (!value.isAttached) {
          return Icon(
            TablerIcons.dots_vertical,
            size: 20,
            color: AppColors.tertiaryLabel(context),
          );
        }
        return PanelFilesOverlayMenu(
          controller: value,
          isDark: isDark,
          isOverlapping: isOverlapping,
          extraItems: extraItems,
        );
      },
    );
  }
}
