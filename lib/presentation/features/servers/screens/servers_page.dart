import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/entities/panel_node.dart';
import '../../../../domain/entities/panel_type.dart';
import '../../../../domain/entities/server.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/floating_tab_bar.dart';
import '../../../common/components/frosted_action_button.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../baota/screens/baota_server_detail_page.dart';
import '../../ssh_server/screens/ssh_server_detail_page.dart';
import '../providers/node_providers.dart';
import '../providers/node_selection_provider.dart';
import '../providers/servers_provider.dart';
import '../providers/ssh_servers_provider.dart';
import '../widgets/add_server_sheet.dart';
import '../widgets/panel_type_picker_sheet.dart';
import '../widgets/server_card.dart';
import '../widgets/server_context_menu.dart';
import '../widgets/server_group_card.dart';
import '../widgets/server_ip_visibility.dart';
import 'servers_settings_tab.dart';

class ServersPage extends ConsumerStatefulWidget {
  const ServersPage({super.key});

  @override
  ConsumerState<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends ConsumerState<ServersPage>
    with RouteAware, WidgetsBindingObserver {
  List<FloatingTabItemData> _tabItems(BuildContext context) => [
    FloatingTabItemData(
      icon: CupertinoIcons.rectangle_stack,
      activeIcon: CupertinoIcons.rectangle_stack_fill,
      label: context.l10n.nav_servers,
      nativeSymbol: 'rectangle.stack.fill',
    ),
    FloatingTabItemData(
      icon: CupertinoIcons.gear,
      activeIcon: CupertinoIcons.gear_solid,
      label: context.l10n.nav_settings,
      nativeSymbol: 'gearshape.fill',
    ),
  ];

  int _selectedIndex = 0;
  Timer? _refreshTimer;
  Timer? _popRefreshTimer;
  ProviderSubscription<AsyncValue<AppSettings>>? _settingsSubscription;
  bool _autoRefreshEnabled = true;
  int _refreshIntervalSeconds =
      AppSettingsController.defaultServersRefreshIntervalSeconds;
  bool _isCurrentRoute = true;
  bool _isForeground = true;
  DateTime? _lastNodeRefreshAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settingsSubscription = ref.listenManual<AsyncValue<AppSettings>>(
      appSettingsControllerProvider,
      (_, next) => _applyRefreshSettings(next.valueOrNull),
      fireImmediately: true,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isForeground = state == AppLifecycleState.resumed;
    if (isForeground == _isForeground) return;
    _isForeground = isForeground;
    if (!isForeground) {
      _stopTimer();
      _popRefreshTimer?.cancel();
      return;
    }
    if (_isCurrentRoute) {
      _syncTimerWithSettings();
      _refreshServerSnapshots();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context)!);
  }

  @override
  void didPushNext() {
    _isCurrentRoute = false;
    _popRefreshTimer?.cancel();
    _stopTimer();
  }

  @override
  void didPopNext() {
    _isCurrentRoute = true;
    _syncTimerWithSettings();
    // 等返回动画结束再刷新卡片快照，避免在转场期间同时重建整页列表
    // 与发起网络请求，造成退出页面时的掉帧。
    _popRefreshTimer?.cancel();
    _popRefreshTimer = Timer(const Duration(milliseconds: 320), () {
      if (mounted) _refreshServerSnapshots();
    });
  }

  void _applyRefreshSettings(AppSettings? settings) {
    _autoRefreshEnabled = settings?.serversAutoRefreshEnabled ?? true;
    _refreshIntervalSeconds =
        settings?.serversRefreshIntervalSeconds ??
        AppSettingsController.defaultServersRefreshIntervalSeconds;
    _syncTimerWithSettings();
  }

  void _syncTimerWithSettings() {
    if (!_isCurrentRoute || !_isForeground || !_autoRefreshEnabled) {
      _stopTimer();
      return;
    }
    _startTimer(Duration(seconds: _refreshIntervalSeconds));
  }

  void _startTimer(Duration interval) {
    _stopTimer();
    _refreshTimer = Timer.periodic(interval, (_) => _refreshServerSnapshots());
  }

  void _stopTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _settingsSubscription?.close();
    _popRefreshTimer?.cancel();
    _stopTimer();
    super.dispose();
  }

  void _selectTab(int index) {
    setState(() => _selectedIndex = index);
    if (index == 0) {
      _refreshServerSnapshots();
    }
  }

  void _refreshServerSnapshots() {
    if (!mounted || _selectedIndex != 0) return;
    final servers = ref.read(serversNotifierProvider).valueOrNull;
    if (servers == null || servers.isEmpty) return;
    final now = DateTime.now();
    final shouldRefreshNodes =
        _lastNodeRefreshAt == null ||
        now.difference(_lastNodeRefreshAt!) >= const Duration(seconds: 30);
    if (shouldRefreshNodes) {
      _lastNodeRefreshAt = now;
    }
    for (final server in servers) {
      if (server.sshEnabled) {
        ref.invalidate(sshDashboardSnapshotProvider(server.id));
      }
      if (server.onePanelEnabled || server.baotaEnabled) {
        ref.invalidate(serverDashboardSnapshotProvider(server.id));
        if (server.onePanelEnabled &&
            server.isProActive &&
            shouldRefreshNodes) {
          ref.invalidate(serverNodesProvider(server.id));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabItems = _tabItems(context);

    return CupertinoPageScaffold(
      backgroundColor: AppColors.background(context),
      child: Stack(
        children: [
          IndexedStack(
            index: _selectedIndex,
            children: [
              _ServerListTab(onAddServer: _handleAddServer),
              const ServersSettingsTab(),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FloatingTabBar(
              items: tabItems,
              selectedIndex: _selectedIndex,
              onTabSelected: _selectTab,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleAddServer() async {
    await AddServerSheet.show(context);
  }
}

class _ServerListTab extends ConsumerStatefulWidget {
  final VoidCallback onAddServer;

  const _ServerListTab({required this.onAddServer});

  @override
  ConsumerState<_ServerListTab> createState() => _ServerListTabState();
}

class _ServerListTabState extends ConsumerState<_ServerListTab> {
  List<Server>? _orderedServers;
  List<int> _sourceIds = const [];
  bool _isSorting = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final serversAsync = ref.watch(serversNotifierProvider);
    final cardStyle =
        ref.watch(appSettingsControllerProvider).valueOrNull?.serverCardStyle ??
        ServerCardStyle.simple;

    return FrostedScaffold(
      title: _greeting(context),
      showBackButton: false,
      largeTitle: true,
      fadeOutDistance: 41,
      trailingBuilder: (isDark, isOverlapping) {
        if (_isSorting) {
          return FrostedActionButton(
            text: l10n.common_done,
            isDark: isDark,
            isOverlapping: isOverlapping,
            onTap: () => setState(() => _isSorting = false),
          );
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ServerIpVisibilityHeaderButton(
              isDark: isDark,
              isOverlapping: isOverlapping,
            ),
            const SizedBox(width: 8),
            FrostedActionButton(
              text: '',
              icon: CupertinoIcons.add,
              isDark: isDark,
              isOverlapping: isOverlapping,
              onTap: widget.onAddServer,
            ),
          ],
        );
      },
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: FrostedScaffold.contentTopPadding(context) + 60,
            ),
          ),
          if (_isSorting)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryBackground(
                      context,
                    ).withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.separator(
                        context,
                      ).withValues(alpha: 0.12),
                      width: 0.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        CupertinoIcons.line_horizontal_3,
                        size: 18,
                        color: AppColors.secondaryLabel(context),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.servers_sortHint,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          serversAsync.when(
            data: (servers) {
              final orderedServers = _syncOrderedServers(servers);
              if (servers.isEmpty) {
                return SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 120),
                    child: Center(
                      child: AppEmptyState(
                        icon: CupertinoIcons.rectangle_stack,
                        title: l10n.servers_empty,
                        subtitle: l10n.servers_emptySubtitle,
                        actionLabel: l10n.servers_addServer,
                        onAction: widget.onAddServer,
                      ),
                    ),
                  ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 132),
                sliver: SliverReorderableList(
                  itemBuilder: (context, index) {
                    final server = orderedServers[index];
                    return Padding(
                      key: ValueKey(server.id),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Builder(
                        builder: (itemContext) {
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onLongPress: _isSorting
                                ? null
                                : () => _showServerMenu(itemContext, server),
                            child: _isSorting
                                ? ReorderableDragStartListener(
                                    index: index,
                                    child: _buildServerCard(
                                      server,
                                      cardStyle,
                                      interactive: false,
                                    ),
                                  )
                                : _buildServerCard(
                                    server,
                                    cardStyle,
                                    interactive: true,
                                  ),
                          );
                        },
                      ),
                    );
                  },
                  itemCount: orderedServers.length,
                  onReorder: _reorderServers,
                ),
              );
            },
            loading: () => const PanelListSkeletonSliver(
              itemCount: 3,
              itemHeight: 154,
              padding: EdgeInsets.fromLTRB(16, 0, 16, 132),
              spacing: 12,
            ),
            error: (err, stack) => SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 120),
                child: AppErrorState(
                  title: l10n.servers_loadFailedTitle,
                  error: err,
                  onRetry: () => ref.invalidate(serversNotifierProvider),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showServerMenu(BuildContext itemContext, Server server) {
    ServerContextMenu.show(
      itemContext,
      onSort: () => setState(() => _isSorting = true),
      onEdit: () => AddServerSheet.edit(context, server),
      onDelete: () => _confirmDelete(server),
    );
  }

  Widget _buildServerCard(
    Server server,
    ServerCardStyle cardStyle, {
    required bool interactive,
  }) {
    if (server.isProActive && server.onePanelEnabled) {
      return _ProServerCardView(
        server: server,
        style: cardStyle,
        interactive: interactive,
        onOpenNode: (nodeName) => _openNode(server, nodeName),
        onLongPressNode: interactive
            ? (anchorContext, _) => _showServerMenu(anchorContext, server)
            : null,
        onLongPressHeader: interactive
            ? (anchorContext) => _showServerMenu(anchorContext, server)
            : null,
      );
    }
    return ServerCard(
      server: server,
      style: cardStyle,
      onTap: interactive
          ? () => _openServer(server, PanelNode.localName)
          : null,
    );
  }

  Future<void> _openServer(Server server, String nodeName) async {
    final enabledTypes = server.enabledPanelTypes;
    if (enabledTypes.isEmpty) return;
    if (enabledTypes.length == 1) {
      await _openProtocol(server, enabledTypes.first, nodeName);
      return;
    }
    final type = await showActionSheet<PanelType>(
      context: context,
      builder: (_) => _ServerProtocolPickerSheet(server: server),
    );
    if (type == null || !mounted) return;
    await _openProtocol(server, type, PanelNode.localName);
  }

  Future<void> _openProtocol(
    Server server,
    PanelType type,
    String nodeName,
  ) async {
    if (type == PanelType.bareMetal) {
      await Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => SshServerDetailPage(serverId: server.id),
        ),
      );
      return;
    }
    if (type == PanelType.baota) {
      await Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => BaotaServerDetailPage(serverId: server.id),
        ),
      );
      return;
    }
    await ref
        .read(activeNodeControllerProvider(server.id).notifier)
        .select(nodeName);
    if (!mounted) return;
    context.push('/server/${server.id}');
  }

  Future<void> _openNode(Server server, String nodeName) {
    final type = server.onePanelEnabled
        ? PanelType.onePanel
        : (server.baotaEnabled ? PanelType.baota : PanelType.bareMetal);
    return _openProtocol(server, type, nodeName);
  }

  Future<void> _confirmDelete(Server server) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(context.l10n.servers_deleteTitle),
        content: Text(context.l10n.servers_deleteContent(server.displayName)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.common_cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.common_delete),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref.read(serversNotifierProvider.notifier).removeServer(server.id);
  }

  String _greeting(BuildContext context) {
    final hour = DateTime.now().hour;
    final l10n = context.l10n;
    if (hour < 5) return l10n.home_greeting_lateNight;
    if (hour < 11) return l10n.home_greeting_morning;
    if (hour < 13) return l10n.home_greeting_noon;
    if (hour < 18) return l10n.home_greeting_afternoon;
    return l10n.home_greeting_evening;
  }

  List<Server> _syncOrderedServers(List<Server> servers) {
    final ids = [for (final server in servers) server.id];
    if (_orderedServers == null || !_sameIds(ids, _sourceIds)) {
      _orderedServers = [...servers];
      _sourceIds = ids;
      return _orderedServers!;
    }

    final latestById = {for (final server in servers) server.id: server};
    final orderedIds = [for (final server in _orderedServers!) server.id];
    _orderedServers = [
      for (final id in orderedIds)
        if (latestById.containsKey(id)) latestById[id]!,
    ];
    return _orderedServers!;
  }

  void _reorderServers(int oldIndex, int newIndex) {
    final orderedServers = _orderedServers;
    if (orderedServers == null) return;

    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final moved = orderedServers.removeAt(oldIndex);
      orderedServers.insert(newIndex, moved);
      _sourceIds = [for (final server in orderedServers) server.id];
    });

    ref.read(serversNotifierProvider.notifier).reorderServers([
      for (final server in orderedServers) server.id,
    ]);
  }

  bool _sameIds(List<int> first, List<int> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (first[i] != second[i]) return false;
    }
    return true;
  }
}

/// 专业版面板卡片：拿到实时节点后再决定展示多机组卡还是普通单卡。
///
/// 添加面板时可能因网络抖动没拉到节点；这里在缓存为空时主动拉取一次，
/// 让「手动覆盖为专业版」或探测失败的场景也能自动出现分组。
class _ProServerCardView extends ConsumerWidget {
  const _ProServerCardView({
    required this.server,
    required this.style,
    required this.interactive,
    required this.onOpenNode,
    this.onLongPressNode,
    this.onLongPressHeader,
  });

  final Server server;
  final ServerCardStyle style;
  final bool interactive;
  final ValueChanged<String> onOpenNode;
  final void Function(BuildContext context, PanelNode node)? onLongPressNode;
  final void Function(BuildContext context)? onLongPressHeader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 探测阶段即使没拿到子节点，Server.nodes 也会被补成 [local]；因此不
    // 能以缓存为空作为「需要刷新」的条件，Pro 面板统一以实时列表为准。
    final nodes =
        ref.watch(serverNodesProvider(server.id)).valueOrNull ?? server.nodes;
    final hasChildren = nodes.any((node) => !node.isLocal);

    if (!hasChildren) {
      return ServerCard(
        server: server,
        style: style,
        onTap: interactive ? () => onOpenNode(PanelNode.localName) : null,
      );
    }

    return ServerGroupCard(
      server: server,
      style: style,
      onOpenNode: interactive ? onOpenNode : (_) {},
      onLongPressNode: onLongPressNode,
      onLongPressHeader: onLongPressHeader,
    );
  }
}

class _ServerProtocolPickerSheet extends ConsumerWidget {
  const _ServerProtocolPickerSheet({required this.server});

  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final types = server.enabledPanelTypes;
    final showIp = ref.watch(serverIpVisibleAllProvider);
    return ActionSheetScaffold(
      isAdaptive: true,
      showHandle: false,
      isFloating: true,
      contentPadding: EdgeInsets.zero,
      panelHeader: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 10, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.servers_choosePanelTypeTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                ),
              ),
            ),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: () => Navigator.pop(context),
              child: Text(
                l10n.common_cancel,
                style: TextStyle(
                  color: AppColors.secondaryLabel(context),
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          for (final type in types)
            _ServerProtocolOption(
              server: server,
              type: type,
              showIp: showIp,
              onTap: () => Navigator.of(context).pop(type),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _ServerProtocolOption extends StatelessWidget {
  const _ServerProtocolOption({
    required this.server,
    required this.type,
    required this.showIp,
    required this.onTap,
  });

  final Server server;
  final PanelType type;
  final bool showIp;
  final VoidCallback onTap;

  String _maskedAddress(String value) =>
      showIp ? value : maskServerAddress(value);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = type.color(context);
    final title = switch (type) {
      PanelType.bareMetal => 'SSH',
      _ => type.label(l10n),
    };
    final subtitle = switch (type) {
      PanelType.bareMetal => server.sshUsername,
      PanelType.baota => _maskedAddress('${server.host}:${server.baotaPort}'),
      PanelType.onePanel =>
        _maskedAddress('${server.host}:${server.onePanelPort}'),
    };
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.secondaryBackground(
            context,
          ).withValues(alpha: 0.58),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppColors.separator(context).withValues(alpha: 0.14),
            width: 0.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(type.icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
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
            Icon(
              TablerIcons.chevron_right,
              size: 16,
              color: AppColors.tertiaryLabel(context),
            ),
          ],
        ),
      ),
    );
  }
}
