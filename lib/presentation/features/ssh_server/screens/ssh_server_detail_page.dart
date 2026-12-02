import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../common/components/floating_tab_bar.dart';
import '../../../common/components/frosted_action_button.dart';
import '../../../common/components/frosted_header.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/file/panel_files_controller.dart';
import '../../../common/file/panel_files_overlay_menu.dart';
import '../../servers/providers/servers_provider.dart';
import '../tabs/ssh_containers_tab.dart';
import '../tabs/ssh_files_tab.dart';
import '../tabs/ssh_more_tab.dart';
import '../tabs/ssh_overview_tab.dart';
import '../widgets/ssh_tools_sheets.dart';

/// 纯 SSH 服务器详情页。
///
/// 与 1Panel 面板详情页分开，只保留主机本身适用的能力：
/// 概览、终端、SFTP 文件和进程。
class SshServerDetailPage extends ConsumerStatefulWidget {
  const SshServerDetailPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<SshServerDetailPage> createState() =>
      _SshServerDetailPageState();
}

class _SshServerDetailPageState extends ConsumerState<SshServerDetailPage> {
  int _selectedIndex = 0;
  final Set<int> _mountedTabs = {0};
  final PanelFilesController _filesController = PanelFilesController();

  @override
  void dispose() {
    _filesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final servers = ref.watch(serversNotifierProvider).valueOrNull;
    String title = 'SSH';
    if (servers != null) {
      for (final server in servers) {
        if (server.id == widget.serverId) {
          title = server.displayName;
          break;
        }
      }
    }

    final tabItems = [
      FloatingTabItemData(
        icon: TablerIcons.chart_line,
        activeIcon: TablerIcons.chart_line,
        label: l10n.ssh_tabOverview,
      ),
      FloatingTabItemData(
        icon: TablerIcons.folder,
        activeIcon: TablerIcons.folder,
        label: l10n.ssh_tabFiles,
      ),
      FloatingTabItemData(
        icon: TablerIcons.box,
        activeIcon: TablerIcons.box,
        label: l10n.ssh_tabContainers,
      ),
      FloatingTabItemData(
        icon: TablerIcons.dots,
        activeIcon: TablerIcons.dots,
        label: l10n.ssh_tabMore,
      ),
    ];
    // 键盘打开时隐藏标签栏，把空间留给终端输入与快捷键栏。
    final showTabBar = MediaQuery.viewInsetsOf(context).bottom == 0;

    return CupertinoPageScaffold(
      backgroundColor: AppColors.background(context),
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(
              top: FrostedScaffold.contentTopPadding(context) + 4,
            ),
            child: Column(
              children: [
                Expanded(
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: [
                      if (_mountedTabs.contains(0))
                        TickerMode(
                          enabled: _selectedIndex == 0,
                          child: SshOverviewTab(
                            serverId: widget.serverId,
                            isActive: _selectedIndex == 0,
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(1))
                        SshFilesTab(
                          serverId: widget.serverId,
                          isActive: _selectedIndex == 1,
                          controller: _filesController,
                        )
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(2))
                        TickerMode(
                          enabled: _selectedIndex == 2,
                          child: SshContainersTab(
                            serverId: widget.serverId,
                            isActive: _selectedIndex == 2,
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(3))
                        SshMoreTab(serverId: widget.serverId)
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                ),
                if (showTabBar)
                  FloatingTabBar(
                    items: tabItems,
                    selectedIndex: _selectedIndex,
                    expandItems: true,
                    horizontalMargin: 16,
                    contentHorizontalPadding: 8,
                    onTabSelected: (index) {
                      if (index == _selectedIndex) return;
                      setState(() {
                        _selectedIndex = index;
                        _mountedTabs.add(index);
                      });
                    },
                  ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FrostedHeader(
              title: title,
              onBack: () => Navigator.of(context).maybePop(),
              trailingBuilder: switch (_selectedIndex) {
                0 => (isDark, isOverlapping) => FrostedActionButton(
                  text: '',
                  icon: TablerIcons.tool,
                  isDark: isDark,
                  isOverlapping: isOverlapping,
                  onTap: () =>
                      showSshToolsSheet(context, serverId: widget.serverId),
                ),
                1 => (isDark, isOverlapping) => PanelFilesMenuTrailing(
                  controller: _filesController,
                  isDark: isDark,
                  isOverlapping: isOverlapping,
                ),
                _ => null,
              },
            ),
          ),
        ],
      ),
    );
  }
}
