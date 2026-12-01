import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

class BaotaDatabasesTab extends ConsumerWidget {
  const BaotaDatabasesTab({super.key, required this.serverId});

  final int serverId;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(baotaDatabasesProvider(serverId));
    ref.invalidate(baotaDatabaseServiceProvider(serverId));
    await ref.read(baotaDatabasesProvider(serverId).future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final databases = ref.watch(baotaDatabasesProvider(serverId));
    return databases.when(
      loading: () => const BaotaLoadingView(),
      error: (error, _) => BaotaErrorView(
        error: error,
        onRetry: () {
          ref.invalidate(baotaDatabasesProvider(serverId));
          ref.invalidate(baotaDatabaseServiceProvider(serverId));
        },
      ),
      data: (items) {
        if (items.isEmpty) {
          // MySQL 未安装/未启动时面板同样返回空列表，明确提示原因，
          // 避免用户误以为客户端没有解析到数据。
          final serviceAvailable = ref
              .watch(baotaDatabaseServiceProvider(serverId))
              .valueOrNull;
          return BaotaEmptyView(
            icon: TablerIcons.database,
            title: serviceAvailable == false
                ? l10n.baota_databaseServiceUnavailable
                : l10n.baota_databasesEmpty,
            onRefresh: () => _refresh(ref),
          );
        }
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: () => _refresh(ref)),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
              sliver: SliverList.list(
                children: [for (final item in items) _DatabaseCard(item: item)],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DatabaseCard extends StatelessWidget {
  const _DatabaseCard({required this.item});

  final BaotaDatabase item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = CupertinoColors.systemTeal.resolveFrom(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(TablerIcons.database, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (item.type.isNotEmpty) item.type.toUpperCase(),
                    if (item.username.isNotEmpty)
                      '${l10n.baota_databaseUser}: ${item.username}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                if (item.remark.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.remark,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
