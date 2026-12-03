import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../components/frosted_overlay_menu.dart';
import 'panel_files_controller.dart';

/// 文件页右上角的全局菜单（1Panel / 宝塔 / SSH）。
///
/// 三个面板共用同一套菜单骨架：新建文件或文件夹、刷新、上传，再由各面板
/// 通过 [extraItems] 追加自己的能力（1Panel 的多选/搜索/分享等，宝塔的
/// 回收站）。这样菜单的视觉层级、顺序和交互保持一致。
class PanelFilesOverlayMenu extends StatelessWidget {
  const PanelFilesOverlayMenu({
    super.key,
    this.controller,
    this.isDark = false,
    this.isOverlapping = false,
    this.onCreateFile,
    this.onCreateFolder,
    this.onRefresh,
    this.onUpload,
    this.extraItems = const [],
  });

  /// 共享文件视图的控制器；1Panel 使用自己的控制器时通过回调传入动作。
  final PanelFilesController? controller;
  final bool isDark;
  final bool isOverlapping;

  final VoidCallback? onCreateFile;
  final VoidCallback? onCreateFolder;
  final VoidCallback? onRefresh;
  final VoidCallback? onUpload;

  /// 面板特有的额外菜单项（例如宝塔的回收站、1Panel 的分享/多选）。
  final List<FrostedMenuItem> extraItems;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final createFile = onCreateFile ?? controller?.createFile;
    final createFolder = onCreateFolder ?? controller?.createFolder;
    final refresh = onRefresh ?? controller?.refresh;
    final upload = onUpload ?? controller?.upload;
    return FrostedOverlayMenuButton(
      label: l10n.serverDetail_menu,
      isDark: isDark,
      isOverlapping: isOverlapping,
      items: [
        if (createFile != null || createFolder != null)
          FrostedMenuItem(
            text: l10n.serverDetail_new,
            icon: TablerIcons.plus,
            action: () {},
            children: [
              if (createFile != null)
                FrostedMenuItem(
                  text: l10n.files_createFileTitle,
                  icon: TablerIcons.file_plus,
                  action: createFile,
                ),
              if (createFolder != null)
                FrostedMenuItem(
                  text: l10n.files_createDirectoryTitle,
                  icon: TablerIcons.folder_plus,
                  action: createFolder,
                ),
            ],
          ),
        if (refresh != null)
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: refresh,
          ),
        if (upload != null)
          FrostedMenuItem(
            text: l10n.upload_title,
            icon: TablerIcons.cloud_upload,
            action: upload,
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
