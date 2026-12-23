import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../data/repositories_impl/server_repository_impl.dart';
import '../../../../domain/entities/panel_type.dart';
import '../../../../domain/entities/server.dart';

part 'active_server_provider.g.dart';

/// 当前激活服务器的 id。
///
/// 在 `ServerDetailPage` 入口通过 `ProviderScope.overrides` 注入，
/// 子树内任意 Tab / Provider 可 `ref.watch(activeServerIdProvider)` 获取。
@Riverpod(keepAlive: true)
int activeServerId(Ref ref) => throw UnimplementedError(
  'activeServerIdProvider must be overridden at the ServerDetailPage entry',
);

/// 当前详情页使用的面板类型；同一台服务器同时启用 1Panel 与宝塔时，
/// 由具体详情页显式指定，避免能力矩阵按主面板类型误判。
final activePanelTypeProvider = Provider<PanelType?>(
  (ref) => null,
  dependencies: [activeServerIdProvider],
);

/// 当前激活服务器的完整配置（面板类型、版本、授权）。
@Riverpod(dependencies: [activeServerId])
Future<Server?> activeServer(Ref ref) async {
  final serverId = ref.watch(activeServerIdProvider);
  return ref.watch(serverRepositoryProvider).find(serverId);
}
