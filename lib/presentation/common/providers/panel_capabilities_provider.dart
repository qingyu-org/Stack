import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/panel_capabilities.dart';
import '../../../domain/entities/panel_type.dart';
import '../../features/server_detail/providers/active_server_provider.dart';
import '../../features/servers/providers/servers_provider.dart';

/// 某个服务器的能力矩阵。服务器列表尚未加载时按 1Panel 处理。
final panelCapabilitiesProvider = Provider.family<PanelCapabilities, int>((
  ref,
  serverId,
) {
  final servers = ref.watch(serversNotifierProvider).valueOrNull;
  if (servers != null) {
    for (final server in servers) {
      if (server.id == serverId) {
        return PanelCapabilities.forPanel(server.panelType);
      }
    }
  }
  return PanelCapabilities.onePanel;
});

/// 当前激活服务器的能力矩阵。
///
/// 必须声明 `dependencies: [activeServerIdProvider]`：详情页会在自己的
/// `ProviderScope` 里覆盖 activeServerId，缺少这条声明时 Riverpod 会把
/// 本 Provider 初始化在父容器中（release 下没有断言），读到未覆盖的
/// activeServerId 就会抛 UnimplementedError，整页变成灰屏。
final activePanelCapabilitiesProvider = Provider<PanelCapabilities>((ref) {
  final overrideType = ref.watch(activePanelTypeProvider);
  if (overrideType != null) return PanelCapabilities.forPanel(overrideType);
  final serverId = ref.watch(activeServerIdProvider);
  return ref.watch(panelCapabilitiesProvider(serverId));
}, dependencies: [activeServerIdProvider, activePanelTypeProvider]);

/// 面板是否为宝塔；用于少量产品级文案/入口。
final activePanelIsBaotaProvider = Provider<bool>((ref) {
  final overrideType = ref.watch(activePanelTypeProvider);
  if (overrideType != null) return overrideType == PanelType.baota;
  final serverId = ref.watch(activeServerIdProvider);
  final servers = ref.watch(serversNotifierProvider).valueOrNull;
  if (servers != null) {
    for (final server in servers) {
      if (server.id == serverId) {
        return server.panelType == PanelType.baota;
      }
    }
  }
  return false;
}, dependencies: [activeServerIdProvider, activePanelTypeProvider]);
