import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

class BaotaCronTab extends ConsumerStatefulWidget {
  const BaotaCronTab({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaCronTab> createState() => _BaotaCronTabState();
}

class _BaotaCronTabState extends ConsumerState<BaotaCronTab> {
  final Set<String> _busy = {};

  Future<void> _refresh() async {
    ref.invalidate(baotaCronJobsProvider(widget.serverId));
    await ref.read(baotaCronJobsProvider(widget.serverId).future);
  }

  Future<void> _setEnabled(BaotaCronJob job, bool enabled) async {
    if (job.isEnabled == null) return;
    final l10n = context.l10n;
    final key = job.id.isNotEmpty ? job.id : job.name;
    setState(() => _busy.add(key));
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.setCronEnabled(job, enabled);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      ref.invalidate(baotaCronJobsProvider(widget.serverId));
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final jobs = ref.watch(baotaCronJobsProvider(widget.serverId));
    return jobs.when(
      loading: () => const BaotaLoadingView(),
      error: (error, _) => BaotaErrorView(
        error: error,
        onRetry: () => ref.invalidate(baotaCronJobsProvider(widget.serverId)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return BaotaEmptyView(
            icon: TablerIcons.clock,
            title: l10n.baota_cronEmpty,
            onRefresh: _refresh,
          );
        }
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: _refresh),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
              sliver: SliverList.list(
                children: [
                  for (final job in items)
                    _CronCard(
                      job: job,
                      busy: _busy.contains(
                        job.id.isNotEmpty ? job.id : job.name,
                      ),
                      onChanged: job.isEnabled == null
                          ? null
                          : (value) => _setEnabled(job, value),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CronCard extends StatelessWidget {
  const _CronCard({
    required this.job,
    required this.busy,
    required this.onChanged,
  });

  final BaotaCronJob job;
  final bool busy;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final enabled = job.isEnabled;
    final color = enabled == true
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : enabled == false
        ? AppColors.secondaryLabel(context)
        : AppColors.tertiaryLabel(context);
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
            child: Icon(TablerIcons.clock, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.name,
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
                    if (job.type.isNotEmpty) job.type,
                    if (job.period.isNotEmpty) job.period,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            CupertinoSwitch(
              key: ValueKey(
                'baota-cron-switch-${job.id.isNotEmpty ? job.id : job.name}',
              ),
              value: enabled ?? false,
              onChanged: enabled == null ? null : onChanged,
            ),
          const SizedBox(width: 4),
          Text(
            enabled == null
                ? l10n.common_unknown
                : enabled
                ? l10n.baota_enabled
                : l10n.baota_disabled,
            style: TextStyle(fontSize: 10.5, color: color),
          ),
        ],
      ),
    );
  }
}
