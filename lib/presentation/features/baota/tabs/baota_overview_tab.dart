import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dashboard/screens/dashboard_page.dart';
import '../../server_detail/providers/active_server_provider.dart';
import '../../../../domain/entities/panel_type.dart';

/// 宝塔概览。
///
/// 直接复用 1Panel 的概览页：4 宫格指标、CPU/内存趋势线、实时网速曲线、
/// 磁盘与主机详情都来自 `dashboardRepositoryProvider` 的宝塔实现，
/// 避免两套概览 UI 的数据和排版逐渐分叉。
class BaotaOverviewTab extends ConsumerWidget {
  const BaotaOverviewTab({
    super.key,
    required this.serverId,
    this.isActive = true,
  });

  final int serverId;
  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ProviderScope(
      overrides: [
        activeServerIdProvider.overrideWithValue(serverId),
        activePanelTypeProvider.overrideWithValue(PanelType.baota),
      ],
      child: TickerMode(
        enabled: isActive,
        child: DashboardPage(isActive: isActive, includeTopSpacing: false),
      ),
    );
  }
}
