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
final activePanelCapabilitiesProvider = Provider<PanelCapabilities>((ref) {
  final serverId = ref.watch(activeServerIdProvider);
  return ref.watch(panelCapabilitiesProvider(serverId));
});

/// 面板是否为宝塔；用于少量产品级文案/入口。
final activePanelIsBaotaProvider = Provider<bool>((ref) {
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
});
