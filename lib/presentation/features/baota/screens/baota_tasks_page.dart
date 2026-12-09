import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

/// 面板后台任务队列：安装、备份、升级等异步任务的进度。
class BaotaTasksPage extends ConsumerWidget {
  const BaotaTasksPage({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tasks = ref.watch(baotaBackgroundTasksProvider(serverId));
    return FrostedScaffold(
      title: l10n.baota_tasksTitle,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: () =>
            ref.invalidate(baotaBackgroundTasksProvider(serverId)),
        child: const Icon(TablerIcons.refresh, size: 20),
      ),
      body: tasks.when(
        loading: () => const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: PanelListSkeleton(itemCount: 5, itemHeight: 76),
        ),
        error: (error, _) => BaotaErrorView(
          error: error,
          onRetry: () =>
              ref.invalidate(baotaBackgroundTasksProvider(serverId)),
        ),
        data: (items) {
          if (items.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
              children: [
                AppEmptyState(
                  icon: TablerIcons.list_check,
                  title: l10n.baota_tasksEmpty,
                  actionLabel: l10n.common_refresh,
                  onAction: () =>
                      ref.invalidate(baotaBackgroundTasksProvider(serverId)),
                ),
              ],
            );
          }
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              FrostedScaffold.contentTopPadding(context) + 6,
              16,
              32,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) =>
                _TaskCard(task: items[index]),
          );
        },
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task});

  final BaotaBackgroundTask task;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = task.progress;
    return PanelListCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                TablerIcons.list_check,
                size: 18,
                color: CupertinoColors.systemTeal.resolveFrom(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  task.name.isEmpty ? task.id : task.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(
                label: task.status.isEmpty
                    ? (task.isRunning
                          ? l10n.baota_statusRunning
                          : l10n.common_unknown)
                    : task.status,
                active: task.isRunning ? true : null,
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final ratio = progress.clamp(0, 100) / 100;
                return Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.tertiaryBackground(context),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: constraints.maxWidth * ratio,
                      decoration: BoxDecoration(
                        color: CupertinoColors.activeBlue.resolveFrom(context),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 4),
            Text(
              '$progress%',
              style: TextStyle(
                fontSize: 10.5,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
          if (task.message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              task.message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
          if (task.addTime.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              task.addTime,
              style: TextStyle(
                fontSize: 10.5,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
