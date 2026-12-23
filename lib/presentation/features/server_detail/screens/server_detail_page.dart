import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/dio_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/panel_node.dart';
import '../../../../domain/entities/panel_type.dart';
import '../../../../domain/entities/server.dart';
import '../../../common/components/floating_tab_bar.dart';
import '../../../common/components/frosted_header.dart';
import '../../../common/providers/panel_capabilities_provider.dart';
import '../../containers/providers/container_overview_provider.dart';
import '../../containers/screens/containers_page.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../../dashboard/screens/dashboard_page.dart';
import '../../files/screens/files_page.dart';
import '../../more/screens/more_page.dart';
import '../../servers/providers/servers_provider.dart';
import '../../servers/widgets/server_ip_visibility.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../servers/providers/node_providers.dart';
import '../../servers/providers/node_selection_provider.dart';
import '../../websites/providers/websites_provider.dart';
import '../../websites/screens/websites_page.dart';
import '../../../common/components/app_header_search_field.dart';
import '../../files/providers/files_provider.dart';
import '../providers/active_server_provider.dart';
import '../widgets/menus/files_overlay_menu.dart';
import '../widgets/menus/websites_overlay_menu.dart';

/// 面板详情页容器：5 个 Tab（概览 / 网站 / 文件 / 容器 / 更多）。
///
/// 页面接收 [serverId] 并在内部注入 `activeServerIdProvider`。这样任何
/// 入口（路由、服务器卡片、未来的深链）都不再依赖调用方是否记得 override。
/// 此前 1Panel 页面会抛 `activeServerIdProvider must be overridden` 并整页
/// 变成 ErrorWidget。
class ServerDetailPage extends StatelessWidget {
  const ServerDetailPage({
    super.key,
    required this.serverId,
    this.initialIndex = 0,
  });

  final int serverId;
  final int initialIndex;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        activeServerIdProvider.overrideWithValue(serverId),
        activePanelTypeProvider.overrideWithValue(PanelType.onePanel),
      ],
      child: _ServerDetailView(initialIndex: initialIndex),
    );
  }
}

class _ServerDetailView extends ConsumerStatefulWidget {
  const _ServerDetailView({required this.initialIndex});

  final int initialIndex;

  @override
  ConsumerState<_ServerDetailView> createState() => _ServerDetailViewState();
}

class _ServerDetailViewState extends ConsumerState<_ServerDetailView> {
  List<FloatingTabItemData> _tabItems(BuildContext context) => [
    FloatingTabItemData(
      icon: CupertinoIcons.chart_bar_alt_fill,
      activeIcon: CupertinoIcons.chart_bar_alt_fill,
      label: context.l10n.nav_overview,
      nativeSymbol: 'chart.bar.fill',
    ),
    FloatingTabItemData(
      icon: CupertinoIcons.globe,
      activeIcon: CupertinoIcons.globe,
      label: context.l10n.nav_websites,
      nativeSymbol: 'globe',
    ),
    FloatingTabItemData(
      icon: CupertinoIcons.folder,
      activeIcon: CupertinoIcons.folder_fill,
      label: context.l10n.nav_files,
      nativeSymbol: 'folder.fill',
    ),
    FloatingTabItemData(
      icon: CupertinoIcons.cube_box,
      activeIcon: CupertinoIcons.cube_box_fill,
      label: context.l10n.nav_containers,
      nativeSymbol: 'cube.box.fill',
    ),
    FloatingTabItemData(
      icon: CupertinoIcons.ellipsis,
      activeIcon: CupertinoIcons.ellipsis_circle_fill,
      label: context.l10n.nav_more,
      nativeSymbol: 'ellipsis.circle.fill',
    ),
  ];

  late int _selectedIndex;
  final Map<int, double> _scrollOffsets = {};

  /// 已访问过的 Tab。未访问的 Tab 不构建，避免进入详情页时同时挂载
  /// 概览、网站、文件、容器、更多 5 个页面并并发发起请求造成首帧卡顿。
  late final Set<int> _mountedTabs;
  bool _isTabBarVisible = true;
  bool _scrollStateUpdateScheduled = false;

  // Search state for Files
  bool _isSearchMode = false;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex.clamp(0, 4).toInt();
    _mountedTabs = {_selectedIndex};
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _searchFilesDebounced(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      ref.read(filesControllerProvider.notifier).search(value);
    });
  }

  void _clearFileSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    ref.read(filesControllerProvider.notifier).search('');
  }

  void _searchWebsitesDebounced(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      ref.read(websitesControllerProvider.notifier).search(value);
    });
  }

  void _clearWebsiteSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    ref.read(websitesControllerProvider.notifier).search('');
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification.metrics.axis != Axis.vertical) return false;

    final currentPixels = notification.metrics.pixels;
    final hasKnownOffset = _scrollOffsets.containsKey(_selectedIndex);
    final oldPixels = _scrollOffsets[_selectedIndex] ?? 0;
    final delta = currentPixels - oldPixels;
    _scrollOffsets[_selectedIndex] = currentPixels;

    var shouldShowTabBar = _isTabBarVisible;
    final isUserScrollUpdate =
        notification is ScrollUpdateNotification &&
        notification.dragDetails != null;
    if (hasKnownOffset && isUserScrollUpdate) {
      if (delta > 2 && currentPixels > 50 && shouldShowTabBar) {
        shouldShowTabBar = false;
      } else if (delta < -2 && !shouldShowTabBar) {
        shouldShowTabBar = true;
      }
    }

    const threshold = 20.0;
    final wasOverlapping = oldPixels > threshold;
    final isNowOverlapping = currentPixels > threshold;

    final tabBarChanged = shouldShowTabBar != _isTabBarVisible;
    if (tabBarChanged || wasOverlapping != isNowOverlapping) {
      if (_scrollStateUpdateScheduled) return false;
      _scrollStateUpdateScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollStateUpdateScheduled = false;
        if (!mounted) return;
        setState(() {
          _scrollOffsets[_selectedIndex] = currentPixels;
          _isTabBarVisible = shouldShowTabBar;
        });
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tabItems = _tabItems(context);
    final activeServerId = ref.watch(activeServerIdProvider);
    final capabilities = ref.watch(activePanelCapabilitiesProvider);
    final serversAsync = ref.watch(serversNotifierProvider);
    Server? activeServer;
    final baseTitle = serversAsync.maybeWhen(
      data: (servers) {
        for (final server in servers) {
          if (server.id == activeServerId) {
            activeServer = server;
            return server.displayName;
          }
        }
        return l10n.serverDetail_title;
      },
      orElse: () => l10n.serverDetail_title,
    );
    final isProPanel = activeServer?.isProActive == true;
    final activeNodeName =
        ref.watch(activeNodeControllerProvider(activeServerId)).valueOrNull ??
        PanelNode.localName;
    final nodesAsync = isProPanel
        ? ref.watch(serverNodesProvider(activeServerId))
        : null;
    final nodes =
        nodesAsync?.valueOrNull ?? activeServer?.nodes ?? const <PanelNode>[];
    final showNodeSwitcher = isProPanel && nodes.length > 1;
    final showIp = ref.watch(serverIpVisibleAllProvider);
    final title = showIp ? baseTitle : maskServerAddress(baseTitle);
    final currentScroll = _scrollOffsets[_selectedIndex] ?? 0;
    final isOverlapping = currentScroll > 20;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final pinTabBar =
        ref.watch(appSettingsControllerProvider).valueOrNull?.pinTabBar ?? true;
    final showTabBar = (pinTabBar || _isTabBarVisible) && bottomInset == 0;

    return CupertinoPageScaffold(
      backgroundColor: AppColors.background(context),
      child: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScrollNotification,
            child: IndexedStack(
              index: _selectedIndex,
              children: [
                if (_mountedTabs.contains(0))
                  TickerMode(
                    enabled: _selectedIndex == 0,
                    child: DashboardPage(isActive: _selectedIndex == 0),
                  )
                else
                  const SizedBox.shrink(),
                if (_mountedTabs.contains(1))
                  TickerMode(
                    enabled: _selectedIndex == 1,
                    child: WebsitesPage(isActive: _selectedIndex == 1),
                  )
                else
                  const SizedBox.shrink(),
                if (_mountedTabs.contains(2))
                  capabilities.files
                      ? TickerMode(
                          enabled: _selectedIndex == 2,
                          child: FilesPage(tabBarVisible: showTabBar),
                        )
                      : _UnsupportedPanelTab(
                          icon: CupertinoIcons.folder,
                          title: l10n.nav_files,
                          message: l10n.baotaTools_unsupported,
                        )
                else
                  const SizedBox.shrink(),
                if (_mountedTabs.contains(3))
                  capabilities.containers
                      ? TickerMode(
                          enabled: _selectedIndex == 3,
                          child: ContainersPage(isActive: _selectedIndex == 3),
                        )
                      : _UnsupportedPanelTab(
                          icon: CupertinoIcons.cube_box,
                          title: l10n.nav_containers,
                          message: l10n.baotaTools_unsupported,
                        )
                else
                  const SizedBox.shrink(),
                if (_mountedTabs.contains(4))
                  TickerMode(
                    enabled: _selectedIndex == 4,
                    child: MorePage(onOpenFilesPath: _openFilesPath),
                  )
                else
                  const SizedBox.shrink(),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FrostedHeader(
              title: _isSearchMode ? '' : title,
              titleSuffix:
                  !_isSearchMode && showNodeSwitcher && activeServer != null
                  ? _buildNodeChip(activeServer!, nodes, activeNodeName)
                  : null,
              isOverlapping: isOverlapping,
              onBack: _isSearchMode ? null : () => Navigator.of(context).pop(),
              fadeOutDistance: 24,
              rightAvoidance: _isSearchMode ? 102 : 100,
              trailingBuilder: _buildTrailingBuilder(),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.fastOutSlowIn,
            left: 0,
            right: 0,
            bottom: showTabBar ? 0 : -100,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: showTabBar ? 1 : 0,
              child: FloatingTabBar(
                items: tabItems,
                selectedIndex: _selectedIndex,
                expandItems: true,
                horizontalMargin: 16,
                contentHorizontalPadding: 8,
                onTabSelected: (index) {
                  if (index == _selectedIndex) return;
                  final shouldClearFileSearch =
                      _selectedIndex == 2 &&
                      index != 2 &&
                      (_isSearchMode || _searchController.text.isNotEmpty);
                  final shouldClearWebsiteSearch =
                      _selectedIndex == 1 &&
                      index != 1 &&
                      (_isSearchMode || _searchController.text.isNotEmpty);
                  setState(() {
                    _selectedIndex = index;
                    _mountedTabs.add(index);
                    _isSearchMode = false;
                  });
                  if (shouldClearFileSearch) _clearFileSearch();
                  if (shouldClearWebsiteSearch) _clearWebsiteSearch();
                  _refreshTab(index);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget Function(bool isDark, bool isOverlapping)? _buildTrailingBuilder() {
    return switch (_selectedIndex) {
      0 => _buildOverviewTrailing,
      1 => _buildWebsitesMenu,
      2 => _buildFilesTrailing,
      _ => null,
    };
  }

  Widget _buildOverviewTrailing(bool isDark, bool isOverlapping) {
    return ServerIpVisibilityHeaderButton(
      isDark: isDark,
      isOverlapping: isOverlapping,
    );
  }

  Widget _buildNodeChip(
    Server server,
    List<PanelNode> nodes,
    String activeNode,
  ) {
    final label = activeNode == PanelNode.localName
        ? context.l10n.nodes_local
        : activeNode;
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: () => _showNodePicker(server, nodes, activeNode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.secondaryBackground(context).withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppColors.separator(context).withValues(alpha: 0.24),
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 64),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.label(context),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              CupertinoIcons.chevron_down,
              size: 9,
              color: AppColors.tertiaryLabel(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showNodePicker(
    Server server,
    List<PanelNode> nodes,
    String activeNode,
  ) async {
    final l10n = context.l10n;
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(l10n.nodes_switchTitle),
        message: Text(server.displayName),
        actions: [
          for (final node in nodes)
            CupertinoActionSheetAction(
              isDefaultAction: node.name == activeNode,
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _selectNode(server, node.name);
              },
              child: Text(node.isLocal ? l10n.nodes_local : node.displayName),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(l10n.common_cancel),
        ),
      ),
    );
  }

  Future<void> _selectNode(Server server, String nodeName) async {
    await ref
        .read(activeNodeControllerProvider(server.id).notifier)
        .select(nodeName);
    // 等待 DioClient 按新节点重建，再刷新当前 Tab，避免仍用旧节点发请求。
    await ref.read(dioClientProvider(server.id).future);
    if (!mounted) return;
    _refreshTab(_selectedIndex);
    ref.invalidate(serverDashboardSnapshotProvider(server.id));
  }

  Widget _buildFilesTrailing(bool isDark, bool isOverlapping) {
    final filesState = ref.watch(filesControllerProvider).valueOrNull;
    final containSub = filesState?.containSub ?? false;

    if (_isSearchMode) {
      return AppHeaderSearchField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        placeholder: context.l10n.serverDetail_searchFilesPlaceholder,
        onChanged: _searchFilesDebounced,
        onClear: () {
          _searchDebounce?.cancel();
          ref.read(filesControllerProvider.notifier).search('');
        },
        onCancel: () {
          setState(() => _isSearchMode = false);
          _clearFileSearch();
        },
        actions: [_ContainSubSearchButton(selected: containSub)],
      );
    }

    return FilesOverlayMenu(
      isDark: isDark,
      isOverlapping: isOverlapping,
      onSearchModeEnter: () {
        setState(() => _isSearchMode = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocusNode.requestFocus();
        });
      },
    );
  }

  Widget _buildWebsitesMenu(bool isDark, bool isOverlapping) {
    if (_isSearchMode) {
      return AppHeaderSearchField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        placeholder: context.l10n.serverDetail_searchWebsitesPlaceholder,
        onChanged: _searchWebsitesDebounced,
        onClear: () {
          _searchDebounce?.cancel();
          ref.read(websitesControllerProvider.notifier).search('');
        },
        onCancel: () {
          setState(() => _isSearchMode = false);
          _clearWebsiteSearch();
        },
      );
    }

    return WebsitesOverlayMenu(
      isDark: isDark,
      isOverlapping: isOverlapping,
      onSearchModeEnter: () {
        setState(() => _isSearchMode = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocusNode.requestFocus();
        });
      },
    );
  }

  void _refreshTab(int index) {
    final capabilities = ref.read(activePanelCapabilitiesProvider);
    switch (index) {
      case 0:
        ref.read(dashboardControllerProvider.notifier).refreshBase();
        break;
      case 1:
        ref.read(websitesControllerProvider.notifier).refresh();
        break;
      case 2:
        if (!capabilities.files) return;
        ref.read(filesControllerProvider.notifier).refresh(silent: true);
        break;
      case 3:
        if (!capabilities.containers) return;
        ref.read(containerOverviewProvider.notifier).refresh();
        break;
    }
  }

  void _openFilesPath(String path) {
    final targetPath = path.trim();
    if (targetPath.isEmpty) return;

    if (_isSearchMode || _searchController.text.isNotEmpty) {
      _clearFileSearch();
    }

    setState(() {
      _selectedIndex = 2;
      _mountedTabs.add(2);
      _isSearchMode = false;
      _isTabBarVisible = true;
    });
    ref.read(filesControllerProvider.notifier).navigateTo(targetPath);
  }
}

class _UnsupportedPanelTab extends StatelessWidget {
  const _UnsupportedPanelTab({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 46, color: AppColors.tertiaryLabel(context)),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.label(context),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContainSubSearchButton extends ConsumerWidget {
  const _ContainSubSearchButton({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final activeColor = CupertinoColors.activeBlue.resolveFrom(context);
    final borderColor = isDark
        ? CupertinoColors.white.withValues(alpha: 0.08)
        : CupertinoColors.white.withValues(alpha: 0.62);
    final backgroundColor = selected
        ? activeColor.withValues(alpha: isDark ? 0.28 : 0.14)
        : (isDark
              ? const Color(0xFF2C2C2E).withValues(alpha: 0.42)
              : CupertinoColors.systemBackground
                    .resolveFrom(context)
                    .withValues(alpha: 0.54));
    final iconColor = selected
        ? activeColor
        : AppColors.secondaryLabel(context);

    return Tooltip(
      message: selected
          ? context.l10n.serverDetail_includeSubdirectories
          : context.l10n.serverDetail_currentDirectoryOnly,
      child: Semantics(
        button: true,
        selected: selected,
        label: context.l10n.serverDetail_includeSubdirectories,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: 0.5),
          ),
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: const Size(36, 32),
            onPressed: () => ref
                .read(filesControllerProvider.notifier)
                .toggleContainSubSearch(),
            child: Icon(TablerIcons.folder_search, size: 18, color: iconColor),
          ),
        ),
      ),
    );
  }
}
