import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../common/components/floating_tab_bar.dart';
import '../../../common/components/frosted_header.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../servers/providers/servers_provider.dart';
import '../../servers/widgets/server_ip_visibility.dart';
import '../../../common/file/panel_files_controller.dart';
import '../widgets/baota_detail_menus.dart';
import '../tabs/baota_containers_tab.dart';
import '../tabs/baota_files_tab.dart';
import '../tabs/baota_more_tab.dart';
import '../tabs/baota_overview_tab.dart';
import '../tabs/baota_sites_tab.dart';

/// 宝塔面板详情页。
///
/// 与 1Panel 详情页完全分开，避免任何页面误用 `/api/v2` 路由。
class BaotaServerDetailPage extends ConsumerStatefulWidget {
  const BaotaServerDetailPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaServerDetailPage> createState() =>
      _BaotaServerDetailPageState();
}

class _BaotaServerDetailPageState extends ConsumerState<BaotaServerDetailPage> {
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
    final showIp = ref.watch(serverIpVisibleAllProvider);
    final servers = ref.watch(serversNotifierProvider).valueOrNull;
    var title = 'Baota';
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
        label: l10n.baota_tabOverview,
      ),
      FloatingTabItemData(
        icon: TablerIcons.world_www,
        activeIcon: TablerIcons.world_www,
        label: l10n.baota_tabSites,
      ),
      FloatingTabItemData(
        icon: TablerIcons.folder,
        activeIcon: TablerIcons.folder,
        label: l10n.baota_tabFiles,
      ),
      FloatingTabItemData(
        icon: TablerIcons.brand_docker,
        activeIcon: TablerIcons.brand_docker,
        label: l10n.baota_tabContainers,
      ),
      FloatingTabItemData(
        icon: TablerIcons.dots,
        activeIcon: TablerIcons.dots,
        label: l10n.baota_tabMore,
      ),
    ];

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
                        BaotaOverviewTab(
                          serverId: widget.serverId,
                          isActive: _selectedIndex == 0,
                        )
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(1))
                        BaotaSitesTab(serverId: widget.serverId)
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(2))
                        BaotaFilesTab(
                          serverId: widget.serverId,
                          isActive: _selectedIndex == 2,
                          controller: _filesController,
                        )
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(3))
                        BaotaContainersTab(serverId: widget.serverId)
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(4))
                        BaotaMoreTab(serverId: widget.serverId)
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                ),
                if (MediaQuery.viewInsetsOf(context).bottom == 0)
                  FloatingTabBar(
                    items: tabItems,
                    selectedIndex: _selectedIndex,
                    expandItems: true,
                    horizontalMargin: 10,
                    contentHorizontalPadding: 2,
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
              title: showIp ? title : maskServerAddress(title),
              onBack: () => Navigator.of(context).maybePop(),
              rightAvoidance: 92,
              trailingBuilder: (isDark, isOverlapping) {
                return switch (_selectedIndex) {
                  0 => ServerIpVisibilityHeaderButton(
                    isDark: isDark,
                    isOverlapping: isOverlapping,
                  ),
                  1 => BaotaSitesOverlayMenu(
                    serverId: widget.serverId,
                    isDark: isDark,
                    isOverlapping: isOverlapping,
                  ),
                  2 => BaotaFilesOverlayMenu(
                    serverId: widget.serverId,
                    controller: _filesController,
                    isDark: isDark,
                    isOverlapping: isOverlapping,
                  ),
                  _ => const SizedBox.shrink(),
                };
              },
            ),
          ),
        ],
      ),
    );
  }
}
