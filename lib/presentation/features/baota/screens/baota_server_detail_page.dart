import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../common/components/floating_tab_bar.dart';
import '../../../common/components/frosted_header.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../servers/providers/servers_provider.dart';
import '../../websites/screens/create/website_create_static_page.dart';
import '../providers/baota_providers.dart';
import '../tabs/baota_containers_tab.dart';
import '../tabs/baota_cron_tab.dart';
import '../tabs/baota_databases_tab.dart';
import '../tabs/baota_overview_tab.dart';
import '../tabs/baota_sites_tab.dart';
import 'baota_tools_page.dart';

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
        icon: TablerIcons.database,
        activeIcon: TablerIcons.database,
        label: l10n.baota_tabDatabases,
      ),
      FloatingTabItemData(
        icon: TablerIcons.brand_docker,
        activeIcon: TablerIcons.brand_docker,
        label: l10n.baota_tabContainers,
      ),
      FloatingTabItemData(
        icon: TablerIcons.clock,
        activeIcon: TablerIcons.clock,
        label: l10n.baota_tabCron,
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
                        BaotaDatabasesTab(serverId: widget.serverId)
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(3))
                        BaotaContainersTab(serverId: widget.serverId)
                      else
                        const SizedBox.shrink(),
                      if (_mountedTabs.contains(4))
                        BaotaCronTab(serverId: widget.serverId)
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
              title: title,
              onBack: () => Navigator.of(context).maybePop(),
              rightAvoidance: 92,
              trailingBuilder: (isDark, isOverlapping) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    onPressed: () async {
                      await Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) => WebsiteCreateStaticPage(
                            serverId: widget.serverId,
                          ),
                        ),
                      );
                      if (!mounted) return;
                      ref.invalidate(baotaSitesProvider(widget.serverId));
                      ref.invalidate(baotaOverviewProvider(widget.serverId));
                    },
                    child: Icon(
                      CupertinoIcons.add,
                      size: 21,
                      color: AppColors.label(context),
                      semanticLabel: context.l10n.serverDetail_new,
                    ),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    onPressed: () => Navigator.of(context).push(
                      CupertinoPageRoute<void>(
                        builder: (_) =>
                            BaotaToolsPage(serverId: widget.serverId),
                      ),
                    ),
                    child: Icon(
                      TablerIcons.tool,
                      size: 20,
                      color: AppColors.label(context),
                      semanticLabel: l10n.baotaTools_title,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
