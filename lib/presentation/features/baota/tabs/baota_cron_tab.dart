import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/localization/generated/app_localizations.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_cron_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_cron_form_sheet.dart';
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

  Future<BaotaCronApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaCronApi(client);
  }

  String _key(BaotaCronJob job) => job.id.isNotEmpty ? job.id : job.name;

  Future<void> _setEnabled(BaotaCronJob job, bool enabled) async {
    if (job.isEnabled == null) return;
    final l10n = context.l10n;
    final key = _key(job);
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

  Future<void> _openActions(BaotaCronJob job) async {
    final l10n = context.l10n;
    final schedule = baotaCronJobScheduleLabel(l10n, job);
    final kind = job.shellType.isNotEmpty
        ? baotaCronKindLabel(l10n, job.shellType)
        : '';
    final action = await showAppChoiceSheet<String>(
      context,
      title: job.name,
      subtitle: [
        if (schedule.isNotEmpty) schedule,
        if (kind.isNotEmpty) kind,
      ].join(' · '),
      actions: [
        AppChoiceAction(
          label: l10n.baota_cronRunOnce,
          icon: TablerIcons.player_play,
          value: 'run',
        ),
        AppChoiceAction(
          label: l10n.baota_cronLogs,
          icon: TablerIcons.file_text,
          value: 'logs',
        ),
        AppChoiceAction(
          label: l10n.common_edit,
          icon: TablerIcons.pencil,
          value: 'edit',
        ),
        AppChoiceAction(
          label: l10n.common_delete,
          icon: TablerIcons.trash,
          value: 'delete',
          destructive: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'run':
        await _runOnce(job);
      case 'logs':
        await _showLogs(job);
      case 'edit':
        await _openForm(job);
      case 'delete':
        await _delete(job);
    }
  }

  Future<void> _runOnce(BaotaCronJob job) async {
    if (job.id.isEmpty) return;
    final l10n = context.l10n;
    final key = _key(job);
    setState(() => _busy.add(key));
    try {
      await (await _api()).runCronJob(job.id);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_cronRunStarted);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _showLogs(BaotaCronJob job) async {
    if (job.id.isEmpty) return;
    final l10n = context.l10n;
    String logs;
    try {
      logs = await (await _api()).getCronLogs(job.id);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
      return;
    }
    if (!mounted) return;
    await showActionSheet<void>(
      context: context,
      builder: (sheetContext) => ActionSheetScaffold(
        title: l10n.baota_cronLogs,
        isAdaptive: true,
        isFloating: true,
        maxHeightFactor: 0.84,
        trailing: logs.isEmpty
            ? null
            : CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                onPressed: () async {
                  final confirmed = await showAppConfirmSheet(
                    sheetContext,
                    title: l10n.baota_cronClearLog,
                    content: l10n.baota_cronClearLogConfirm,
                    icon: TablerIcons.eraser,
                    confirmText: l10n.baota_cronClearLog,
                    destructive: true,
                  );
                  if (!confirmed || !mounted || !sheetContext.mounted) return;
                  try {
                    await (await _api()).clearCronLogs(job.id);
                    if (!mounted || !sheetContext.mounted) return;
                    Navigator.of(sheetContext).pop();
                    showAppSuccessToast(l10n.baota_cronLogCleared);
                  } catch (error) {
                    if (!mounted) return;
                    showAppErrorToast(
                      l10n.baota_operationFailed,
                      description: '$error',
                    );
                  }
                },
                child: Text(
                  l10n.baota_cronClearLog,
                  style: TextStyle(
                    fontSize: 12,
                    color: CupertinoColors.systemRed.resolveFrom(sheetContext),
                  ),
                ),
              ),
        child: Text(
          logs.isEmpty ? l10n.baota_cronLogsEmpty : logs,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.45,
            fontFamily: 'monospace',
            color: logs.isEmpty
                ? AppColors.tertiaryLabel(sheetContext)
                : AppColors.label(sheetContext),
          ),
        ),
      ),
    );
  }

  Future<void> _delete(BaotaCronJob job) async {
    if (job.id.isEmpty) return;
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.common_delete,
      content: l10n.baota_cronDeleteConfirm(job.name),
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final key = _key(job);
    setState(() => _busy.add(key));
    try {
      await (await _api()).deleteCronJob(job.id);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_cronDeleted);
      ref.invalidate(baotaCronJobsProvider(widget.serverId));
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _openForm([BaotaCronJob? job]) async {
    final l10n = context.l10n;
    final saved = await BaotaCronFormSheet.show(
      context,
      serverId: widget.serverId,
      job: job,
      onSubmit: (draft) async {
        final api = await _api();
        if (job == null) {
          await api.createCronJob(
            name: draft.name,
            type: draft.cycle,
            where1: draft.where1,
            hour: draft.hour,
            minute: draft.minute,
            week: draft.week,
            shellType: draft.kind,
            command: draft.command,
            target: draft.target,
            note: draft.note,
            save: draft.save,
            backupTo: draft.backupTo,
            dbType: draft.dbType,
            exclusion: draft.exclusion,
          );
        } else {
          await api.updateCronJob(
            id: job.id,
            name: draft.name,
            type: draft.cycle,
            where1: draft.where1,
            hour: draft.hour,
            minute: draft.minute,
            week: draft.week,
            shellType: draft.kind,
            command: draft.command,
            target: draft.target,
            note: draft.note,
            save: draft.save,
            backupTo: draft.backupTo,
            dbType: draft.dbType,
            exclusion: draft.exclusion,
          );
        }
      },
    );
    if (saved == true && mounted) {
      ref.invalidate(baotaCronJobsProvider(widget.serverId));
      showAppSuccessToast(
        job == null ? l10n.baota_cronCreated : l10n.baota_cronUpdated,
      );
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
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: _refresh),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              sliver: SliverList.list(
                children: [
                  _AddTile(label: l10n.baota_cronAdd, onTap: _openForm),
                  const SizedBox(height: 10),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Text(
                          l10n.baota_cronEmpty,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    )
                  else
                    for (final job in items)
                      _CronCard(
                        job: job,
                        busy: _busy.contains(_key(job)),
                        onChanged: job.isEnabled == null
                            ? null
                            : (value) => _setEnabled(job, value),
                        onTap: () => _openActions(job),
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

class _AddTile extends StatelessWidget {
  const _AddTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      minimumSize: Size.zero,
      color: CupertinoColors.activeBlue
          .resolveFrom(context)
          .withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(TablerIcons.plus, size: 15),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

class _CronCard extends StatelessWidget {
  const _CronCard({
    required this.job,
    required this.busy,
    required this.onChanged,
    required this.onTap,
  });

  final BaotaCronJob job;
  final bool busy;
  final ValueChanged<bool>? onChanged;
  final VoidCallback onTap;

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
          Expanded(
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              onPressed: busy ? null : onTap,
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
                          _cronSubtitle(l10n, job),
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
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (enabled == null && !busy)
            Text(
              l10n.common_unknown,
              style: TextStyle(fontSize: 10.5, color: color),
            )
          else
            SizedBox(
              width: 51,
              height: 31,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(
                    opacity: busy ? 0.4 : 1,
                    child: AbsorbPointer(
                      absorbing: busy,
                      child: CupertinoSwitch(
                        key: ValueKey(
                          'baota-cron-switch-${job.id.isNotEmpty ? job.id : job.name}',
                        ),
                        value: enabled ?? false,
                        onChanged: onChanged,
                      ),
                    ),
                  ),
                  if (busy) const CupertinoActivityIndicator(radius: 7),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _cronSubtitle(AppLocalizations l10n, BaotaCronJob job) {
  final schedule = baotaCronJobScheduleLabel(l10n, job);
  final kind = job.shellType.isNotEmpty
      ? baotaCronKindLabel(l10n, job.shellType)
      : '';
  return [
    if (schedule.isNotEmpty) schedule,
    if (kind.isNotEmpty) kind,
  ].join(' · ');
}
