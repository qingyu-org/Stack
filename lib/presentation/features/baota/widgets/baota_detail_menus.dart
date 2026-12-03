import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/file/panel_files_controller.dart';
import '../../../common/file/panel_files_overlay_menu.dart';
import '../../websites/screens/create/website_create_static_page.dart';
import '../providers/baota_providers.dart';
import '../screens/baota_recycle_bin_page.dart';

/// 宝塔站点页右上角的全局菜单。
///
/// 与 1Panel 网站页相同的位置和交互：新建站点与刷新；站点自身的域名、
/// 目录、HTTPS、日志则在卡片菜单里。
class BaotaSitesOverlayMenu extends ConsumerWidget {
  const BaotaSitesOverlayMenu({
    super.key,
    required this.serverId,
    required this.isDark,
    required this.isOverlapping,
  });

  final int serverId;
  final bool isDark;
  final bool isOverlapping;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              text: l10n.serverDetail_createStaticWebsite,
              icon: TablerIcons.file_type_html,
              action: () => _createStatic(context),
            ),
          ],
        ),
        FrostedMenuItem(
          text: l10n.common_refresh,
          icon: TablerIcons.refresh,
          action: () {
            ref.invalidate(baotaSitesProvider(serverId));
            ref.invalidate(baotaOverviewProvider(serverId));
          },
        ),
      ],
    );
  }

  Future<void> _createStatic(BuildContext context) async {
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => WebsiteCreateStaticPage(serverId: serverId),
      ),
    );
  }
}

/// 宝塔文件页右上角的全局菜单（与 1Panel 文件管理同样的操作集合）。
class BaotaFilesOverlayMenu extends StatelessWidget {
  const BaotaFilesOverlayMenu({
    super.key,
    required this.serverId,
    required this.controller,
    required this.isDark,
    required this.isOverlapping,
  });

  final int serverId;
  final PanelFilesController? controller;
  final bool isDark;
  final bool isOverlapping;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelFilesMenuTrailing(
      controller: controller,
      isDark: isDark,
      isOverlapping: isOverlapping,
      extraItems: [
        FrostedMenuItem(
          text: l10n.baota_recycleBin,
          icon: TablerIcons.recycle,
          action: () => Navigator.of(context).push(
            CupertinoPageRoute<void>(
              builder: (_) => BaotaRecycleBinPage(serverId: serverId),
            ),
          ),
        ),
      ],
    );
  }
}
