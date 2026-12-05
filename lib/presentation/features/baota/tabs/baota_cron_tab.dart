import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_cron_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/panel_form_sheet.dart';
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
    final action = await showAppChoiceSheet<String>(
      context,
      title: job.name,
      subtitle: [job.type, job.period].where((e) => e.isNotEmpty).join(' · '),
      actions: [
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
      case 'logs':
        await _showLogs(job);
      case 'edit':
        await _openForm(job);
      case 'delete':
        await _delete(job);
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
    // 备份任务的 save/backupTo/db_type 由面板维护，本表单没有完整回显，
    // 编辑会静默覆盖原设置；保留创建能力，编辑仍引导到面板。
    const creatableKinds = {'toShell', 'toUrl', 'site', 'database'};
    if (job != null &&
        job.shellType.isNotEmpty &&
        job.shellType != 'toShell' &&
        job.shellType != 'toUrl') {
      showAppErrorToast(l10n.baota_cronEditUnsupported);
      return;
    }
    if (job != null &&
        const {'day', 'hour', 'week', 'month'}.contains(job.type) &&
        job.where1.trim().isEmpty) {
      // 这类任务使用面板的 where_hour / where_minute 等扩展字段，
      // 本表单只覆盖 where1，避免保存后丢失原时间点。
      showAppErrorToast(l10n.baota_cronEditUnsupported);
      return;
    }
    final nameController = TextEditingController(text: job?.name ?? '');
    final whereController = TextEditingController(text: job?.where1 ?? '');
    final commandController = TextEditingController(text: job?.command ?? '');
    final targetController = TextEditingController(text: job?.target ?? '');
    final noteController = TextEditingController(text: job?.note ?? '');
    final flags = _CronFlags()
      ..cycle = _cycleOf(job?.type)
      ..shellType = creatableKinds.contains(job?.shellType)
          ? job!.shellType
          : 'toShell';
    try {
      final saved = await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: job == null ? l10n.baota_cronAdd : l10n.baota_cronEdit,
          subtitle: l10n.baota_cronFormHint,
          icon: TablerIcons.clock_plus,
          fields: [
            PanelFormField(
              controller: nameController,
              label: l10n.baota_cronName,
              autofocus: job == null,
            ),
            PanelFormField(
              controller: whereController,
              label: l10n.baota_cronInterval,
              placeholder: l10n.baota_cronIntervalHint,
              keyboardType: TextInputType.number,
            ),
            PanelFormField(
              controller: commandController,
              label: l10n.baota_cronCommand,
              placeholder: l10n.baota_cronCommandHint,
              maxLines: 3,
            ),
            PanelFormField(
              controller: targetController,
              label: l10n.baota_cronTarget,
              placeholder: l10n.baota_cronTargetHint,
            ),
            PanelFormField(
              controller: noteController,
              label: l10n.baota_cronNote,
            ),
          ],
          footer: _CronOptions(flags: flags),
          submitLabel: l10n.common_save,
          onSubmit: () async {
            final name = nameController.text.trim();
            final where = whereController.text.trim();
            final command = commandController.text.trim();
            final target = targetController.text.trim();
            final isBackup =
                flags.shellType == 'site' || flags.shellType == 'database';
            final interval = int.tryParse(where);
            if (name.isEmpty ||
                (isBackup ? target.isEmpty : command.isEmpty) ||
                !baotaCronWhereValid(flags.cycle, interval)) {
              showAppErrorToast(l10n.baota_cronInvalid);
              return false;
            }
            final api = await _api();
            if (job == null) {
              await api.createCronJob(
                name: name,
                type: flags.cycle,
                where1: '$interval',
                shellType: flags.shellType,
                command: command,
                target: target,
                note: noteController.text,
              );
            } else {
              await api.updateCronJob(
                id: job.id,
                name: name,
                type: flags.cycle,
                where1: '$interval',
                shellType: flags.shellType,
                command: command,
                target: target,
                note: noteController.text,
              );
            }
            ref.invalidate(baotaCronJobsProvider(widget.serverId));
            return true;
          },
        ),
      );
      if (saved == true && mounted) {
        showAppSuccessToast(
          job == null ? l10n.baota_cronCreated : l10n.baota_cronUpdated,
        );
      }
    } finally {
      nameController.dispose();
      whereController.dispose();
      commandController.dispose();
      targetController.dispose();
      noteController.dispose();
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
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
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

class _CronFlags {
  String cycle = 'day';
  String shellType = 'toShell';
}

String _cycleOf(String? type) {
  const supported = {'minute-n', 'hour', 'day', 'day-n', 'week', 'month'};
  return supported.contains(type) ? type! : 'day';
}

/// 各周期 `where1` 的有效范围：间隔、分钟、小时、星期几或日期。
bool baotaCronWhereValid(String cycle, int? value) {
  if (value == null) return false;
  return switch (cycle) {
    'minute-n' || 'day-n' => value >= 1,
    'hour' => value >= 0 && value <= 59,
    'day' => value >= 0 && value <= 23,
    'week' => value >= 1 && value <= 7,
    'month' => value >= 1 && value <= 31,
    _ => false,
  };
}

class _CronOptions extends StatefulWidget {
  const _CronOptions({required this.flags});

  final _CronFlags flags;

  @override
  State<_CronOptions> createState() => _CronOptionsState();
}

class _CronOptionsState extends State<_CronOptions> {
  static const _cycles = ['minute-n', 'hour', 'day', 'day-n', 'week', 'month'];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String cycleLabel(String value) => switch (value) {
      'minute-n' => l10n.baota_cronCycleMinute,
      'hour' => l10n.baota_cronCycleHour,
      'day-n' => l10n.baota_cronCycleDayN,
      'week' => l10n.baota_cronCycleWeek,
      'month' => l10n.baota_cronCycleMonth,
      _ => l10n.baota_cronCycleDay,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.baota_cronCycle,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final value in _cycles)
              _Choice(
                label: cycleLabel(value),
                selected: widget.flags.cycle == value,
                onTap: () => setState(() => widget.flags.cycle = value),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          l10n.baota_cronKind,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _Choice(
              label: l10n.baota_cronKindShell,
              selected: widget.flags.shellType == 'toShell',
              onTap: () => setState(() => widget.flags.shellType = 'toShell'),
            ),
            _Choice(
              label: l10n.baota_cronKindUrl,
              selected: widget.flags.shellType == 'toUrl',
              onTap: () => setState(() => widget.flags.shellType = 'toUrl'),
            ),
            _Choice(
              label: l10n.baota_cronKindSiteBackup,
              selected: widget.flags.shellType == 'site',
              onTap: () => setState(() => widget.flags.shellType = 'site'),
            ),
            _Choice(
              label: l10n.baota_cronKindDatabaseBackup,
              selected: widget.flags.shellType == 'database',
              onTap: () => setState(() => widget.flags.shellType = 'database'),
            ),
          ],
        ),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? CupertinoColors.activeBlue.resolveFrom(context)
        : AppColors.secondaryLabel(context);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      minimumSize: Size.zero,
      borderRadius: BorderRadius.circular(8),
      color: selected
          ? color.withValues(alpha: 0.12)
          : AppColors.tertiaryBackground(context).withValues(alpha: 0.4),
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: color,
        ),
      ),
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
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else if (enabled == null)
            Text(
              l10n.common_unknown,
              style: TextStyle(fontSize: 10.5, color: color),
            )
          else
            CupertinoSwitch(
              key: ValueKey(
                'baota-cron-switch-${job.id.isNotEmpty ? job.id : job.name}',
              ),
              value: enabled,
              onChanged: onChanged,
            ),
        ],
      ),
    );
  }
}
