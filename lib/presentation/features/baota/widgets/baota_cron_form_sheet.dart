import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/generated/app_localizations.dart';
import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../providers/baota_providers.dart';

String baotaCronCycleLabel(AppLocalizations l10n, String cycle) {
  return switch (cycle) {
    'minute-n' => l10n.baota_cronCycleMinute,
    'hour' => l10n.baota_cronCycleHour,
    'hour-n' => l10n.baota_cronCycleHourN,
    'day' => l10n.baota_cronCycleDay,
    'day-n' => l10n.baota_cronCycleDayN,
    'week' => l10n.baota_cronCycleWeek,
    'month' => l10n.baota_cronCycleMonth,
    _ => l10n.baota_cronCycleDay,
  };
}

String baotaCronKindLabel(AppLocalizations l10n, String kind) {
  return switch (kind) {
    'toShell' => l10n.baota_cronKindShell,
    'toUrl' => l10n.baota_cronKindUrl,
    'toPython' => l10n.baota_cronKindPython,
    'rememory' => l10n.baota_cronKindRememory,
    'site' || 'toBackup' => l10n.baota_cronKindSiteBackup,
    'database' => l10n.baota_cronKindDatabaseBackup,
    _ => kind,
  };
}

String baotaCronWeekdayLabel(AppLocalizations l10n, String value) {
  return switch (int.tryParse(value.trim())) {
    1 => l10n.baota_cronWeekdayMon,
    2 => l10n.baota_cronWeekdayTue,
    3 => l10n.baota_cronWeekdayWed,
    4 => l10n.baota_cronWeekdayThu,
    5 => l10n.baota_cronWeekdayFri,
    6 => l10n.baota_cronWeekdaySat,
    0 || 7 => l10n.baota_cronWeekdaySun,
    _ => value,
  };
}

String _baotaCronTime(String hour, String minute) {
  final h = int.tryParse(hour.trim());
  final m = int.tryParse(minute.trim());
  if (h == null || m == null) return '${hour.trim()}:${minute.trim()}';
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// 当前周期对应的可读说明，例如“每天 07:09 执行一次”。
String baotaCronScheduleLabel(
  AppLocalizations l10n, {
  required String cycle,
  String where1 = '',
  String hour = '',
  String minute = '',
  String week = '',
}) {
  final value = where1.trim().isEmpty ? '?' : where1.trim();
  switch (cycle) {
    case 'minute-n':
      return l10n.baota_cronScheduleMinuteN(value);
    case 'hour-n':
      return l10n.baota_cronScheduleHourN(
        value,
        minute.trim().isEmpty ? '0' : minute.trim(),
      );
    case 'hour':
      return l10n.baota_cronScheduleHour(
        minute.trim().isEmpty ? '0' : minute.trim(),
      );
    case 'day-n':
      return l10n.baota_cronScheduleDayN(value, _baotaCronTime(hour, minute));
    case 'week':
      return l10n.baota_cronScheduleWeek(
        baotaCronWeekdayLabel(l10n, week.isEmpty ? '1' : week),
        _baotaCronTime(hour, minute),
      );
    case 'month':
      return l10n.baota_cronScheduleMonth(
        value,
        _baotaCronTime(hour, minute),
      );
    default:
      return l10n.baota_cronScheduleDay(_baotaCronTime(hour, minute));
  }
}

String baotaCronJobScheduleLabel(AppLocalizations l10n, BaotaCronJob job) {
  const knownCycles = {
    'minute-n',
    'hour',
    'hour-n',
    'day',
    'day-n',
    'week',
    'month',
  };
  if (!knownCycles.contains(job.type)) {
    final parts = [
      if (job.whereHour.isNotEmpty || job.whereMinute.isNotEmpty)
        _baotaCronTime(job.whereHour, job.whereMinute),
      if (job.where1.isNotEmpty) job.where1,
    ];
    return parts.isNotEmpty ? parts.join(' · ') : job.period;
  }
  final where1 = job.type == 'week' ? '' : job.where1;
  final week = job.type == 'week'
      ? (job.week.isNotEmpty ? job.week : job.where1)
      : job.week;
  return baotaCronScheduleLabel(
    l10n,
    cycle: job.type,
    where1: where1,
    hour: job.whereHour,
    minute: job.whereMinute,
    week: week,
  );
}

/// 校验指定周期下各时间字段是否合法。
///
/// 面板规则：`minute-n` 只使用 `where1`（间隔分钟）；`hour` 只使用
/// `where_minute`；`hour-n` 使用 `where1`（间隔小时）+ `where_minute`；
/// `day` / `week` / `month` / `day-n` 使用 `where_hour` + `where_minute`，
/// 其中 `week` 用 `where1` 存星期，`month` 用 `where1` 存日期，`day-n`
/// 用 `where1` 存间隔天数。
bool baotaCronScheduleValid({
  required String cycle,
  int? where1,
  int? hour,
  int? minute,
  int? week,
}) {
  bool validMinute(int? v) => v != null && v >= 0 && v <= 59;
  bool validHour(int? v) => v != null && v >= 0 && v <= 23;
  bool validDay(int? v) => v != null && v >= 1 && v <= 31;
  switch (cycle) {
    case 'minute-n':
      return where1 != null && where1 >= 1 && where1 <= 59;
    case 'hour-n':
      return where1 != null &&
          where1 >= 1 &&
          where1 <= 23 &&
          validMinute(minute);
    case 'hour':
      return validMinute(minute);
    case 'day':
      return validHour(hour) && validMinute(minute);
    case 'day-n':
      return validDay(where1) && validHour(hour) && validMinute(minute);
    case 'week':
      return week != null &&
          week >= 1 &&
          week <= 7 &&
          validHour(hour) &&
          validMinute(minute);
    case 'month':
      return validDay(where1) && validHour(hour) && validMinute(minute);
    default:
      return false;
  }
}

class BaotaCronDraft {
  const BaotaCronDraft({
    required this.kind,
    required this.name,
    required this.cycle,
    required this.where1,
    required this.hour,
    required this.minute,
    required this.week,
    required this.command,
    required this.target,
    required this.note,
    required this.save,
    required this.backupTo,
    required this.dbType,
    required this.exclusion,
  });

  final String kind;
  final String name;
  final String cycle;
  final String where1;
  final String hour;
  final String minute;
  final String week;
  final String command;
  final String target;
  final String note;
  final int save;
  final String backupTo;
  final String dbType;
  final String exclusion;
}

/// 计划任务表单：顶部先选任务类型，再显示该类型需要的字段。
class BaotaCronFormSheet extends ConsumerStatefulWidget {
  const BaotaCronFormSheet({
    super.key,
    required this.serverId,
    this.job,
    required this.onSubmit,
  });

  final int serverId;
  final BaotaCronJob? job;
  final Future<void> Function(BaotaCronDraft draft) onSubmit;

  static Future<bool?> show(
    BuildContext context, {
    required int serverId,
    BaotaCronJob? job,
    required Future<void> Function(BaotaCronDraft draft) onSubmit,
  }) {
    return showActionSheet<bool>(
      context: context,
      useRootNavigator: true,
      expand: true,
      builder: (_) => BaotaCronFormSheet(
        serverId: serverId,
        job: job,
        onSubmit: onSubmit,
      ),
    );
  }

  @override
  ConsumerState<BaotaCronFormSheet> createState() => _BaotaCronFormSheetState();
}

class _BaotaCronFormSheetState extends ConsumerState<BaotaCronFormSheet> {
  static const _kinds = [
    'toShell',
    'toUrl',
    'toPython',
    'rememory',
    'site',
    'database',
  ];
  static const _cycles = [
    'minute-n',
    'hour',
    'hour-n',
    'day',
    'day-n',
    'week',
    'month',
  ];

  late final TextEditingController _name;
  late final TextEditingController _where1;
  late final TextEditingController _hour;
  late final TextEditingController _minute;
  late final TextEditingController _command;
  late final TextEditingController _note;
  late final TextEditingController _save;
  late String _kind;
  late String _cycle;
  late String _weekday;
  late String _backupTo;
  late String _dbType;
  late String _exclusion;
  Set<String> _targets = {};
  bool _targetExpanded = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final job = widget.job;
    _name = TextEditingController(text: job?.name ?? '');
    _command = TextEditingController(text: job?.command ?? '');
    _note = TextEditingController(text: job?.note ?? '');
    _save = TextEditingController(text: '${job?.save ?? 3}');
    _backupTo = (job?.backupTo ?? '').trim().isEmpty
        ? 'localhost'
        : job!.backupTo.trim();
    _dbType = (job?.dbType ?? '').trim().isEmpty ? 'mysql' : job!.dbType.trim();
    _exclusion = job?.exclusion ?? '';
    _kind = _normalizeKind(job?.shellType);
    _cycle = _normalizeCycle(job?.type);
    final schedule = _initialSchedule(job, _cycle);
    _where1 = TextEditingController(text: schedule.where1);
    _hour = TextEditingController(text: schedule.hour);
    _minute = TextEditingController(text: schedule.minute);
    _weekday = schedule.weekday;
    if (job != null && _isBackupKind(_kind)) {
      _targets = _parseTargets(job.target);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _where1.dispose();
    _hour.dispose();
    _minute.dispose();
    _command.dispose();
    _note.dispose();
    _save.dispose();
    super.dispose();
  }

  static String _normalizeKind(String? raw) {
    final value = raw == 'toBackup' ? 'site' : (raw ?? '');
    return _kinds.contains(value) ? value : 'toShell';
  }

  static String _normalizeCycle(String? raw) {
    return _cycles.contains(raw) ? raw! : 'day';
  }

  static bool _isBackupKind(String kind) => kind == 'site' || kind == 'database';

  bool get _isBackup => _isBackupKind(_kind);

  static ({String where1, String hour, String minute, String weekday})
  _initialSchedule(BaotaCronJob? job, String cycle) {
    if (job == null) {
      return (where1: '', hour: '0', minute: '0', weekday: '1');
    }
    final hour = job.whereHour.trim();
    final minute = job.whereMinute.trim();
    final where1 = job.where1.trim();
    final rawWeek = job.week.trim().isNotEmpty ? job.week.trim() : where1;
    String nonEmptyOr(String value, String fallback) =>
        value.isEmpty ? fallback : value;
    switch (cycle) {
      case 'minute-n':
        return (
          where1: nonEmptyOr(where1, '1'),
          hour: '',
          minute: '',
          weekday: '1',
        );
      case 'hour-n':
        return (
          where1: nonEmptyOr(where1, '1'),
          hour: '',
          minute: nonEmptyOr(minute, '0'),
          weekday: '1',
        );
      case 'hour':
        return (
          where1: '',
          hour: '',
          minute: nonEmptyOr(minute, nonEmptyOr(where1, '0')),
          weekday: '1',
        );
      case 'week':
        var weekday = rawWeek;
        if (weekday == '0') weekday = '7';
        return (
          where1: '',
          hour: nonEmptyOr(hour, '0'),
          minute: nonEmptyOr(minute, '0'),
          weekday: nonEmptyOr(weekday, '1'),
        );
      case 'day-n':
        return (
          where1: nonEmptyOr(where1, '1'),
          hour: nonEmptyOr(hour, '0'),
          minute: nonEmptyOr(minute, '0'),
          weekday: '1',
        );
      case 'month':
        return (
          where1: nonEmptyOr(where1, '1'),
          hour: nonEmptyOr(hour, '0'),
          minute: nonEmptyOr(minute, '0'),
          weekday: '1',
        );
      default:
        return (
          where1: '',
          hour: nonEmptyOr(hour, nonEmptyOr(where1, '0')),
          minute: nonEmptyOr(minute, '0'),
          weekday: '1',
        );
    }
  }

  static Set<String> _parseTargets(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return <String>{};
    if (trimmed.toUpperCase() == 'ALL') return {'ALL'};
    return trimmed
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet();
  }

  void _selectKind(String kind) {
    if (kind == _kind) return;
    final previousKind = _kind;
    final wasBackup = _isBackupKind(previousKind);
    final isBackup = _isBackupKind(kind);
    setState(() {
      _kind = kind;
      _error = null;
      if (isBackup && (!wasBackup || previousKind != kind)) {
        _targets = {'ALL'};
        _targetExpanded = false;
      } else if (!isBackup) {
        _targetExpanded = false;
      }
    });
  }

  void _toggleAllTargets() {
    setState(() {
      if (_targets.contains('ALL')) {
        _targets = <String>{};
      } else {
        _targets = {'ALL'};
      }
      _error = null;
    });
  }

  void _toggleTarget(String value) {
    setState(() {
      final next = {..._targets};
      if (next.contains('ALL')) next.remove('ALL');
      if (next.contains(value)) {
        next.remove(value);
      } else {
        next.add(value);
      }
      _targets = next;
      _error = null;
    });
  }

  void _removeTarget(String value) {
    setState(() {
      final next = {..._targets};
      next.remove(value);
      _targets = next;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final name = _name.text.trim();
    final where1Int = int.tryParse(_where1.text.trim());
    final hourInt = int.tryParse(_hour.text.trim());
    final minuteInt = int.tryParse(_minute.text.trim());
    final weekInt = int.tryParse(_weekday);
    final valid = baotaCronScheduleValid(
      cycle: _cycle,
      where1: where1Int,
      hour: hourInt,
      minute: minuteInt,
      week: weekInt,
    );
    final command = _command.text.trim();
    final isBackup = _isBackup;
    final target = _targets.contains('ALL') ? 'ALL' : _targets.join(',');
    final needsCommand =
        _kind == 'toShell' || _kind == 'toUrl' || _kind == 'toPython';
    final save = int.tryParse(_save.text.trim()) ?? 3;
    if (name.isEmpty ||
        !valid ||
        (isBackup
            ? (_targets.isEmpty || save < 1)
            : (needsCommand && command.isEmpty))) {
      setState(() => _error = l10n.baota_cronInvalid);
      return;
    }
    final payloadWhere1 = switch (_cycle) {
      'minute-n' || 'hour-n' || 'day-n' || 'month' => '$where1Int',
      'week' => '$weekInt',
      _ => '',
    };
    final payloadHour = switch (_cycle) {
      'day' || 'day-n' || 'week' || 'month' => '$hourInt',
      _ => '',
    };
    final payloadMinute = switch (_cycle) {
      'hour' || 'hour-n' || 'day' || 'day-n' || 'week' || 'month' =>
        '$minuteInt',
      _ => '',
    };
    final payloadWeek = _cycle == 'week' ? '$weekInt' : '';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(
        BaotaCronDraft(
          kind: _kind,
          name: name,
          cycle: _cycle,
          where1: payloadWhere1,
          hour: payloadHour,
          minute: payloadMinute,
          week: payloadWeek,
          command: command,
          target: isBackup ? target : '',
          note: _note.text.trim(),
          save: save,
          backupTo: _backupTo,
          dbType: _dbType,
          exclusion: _exclusion,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$error';
      });
    }
  }

  String _schedulePreview(AppLocalizations l10n) {
    return baotaCronScheduleLabel(
      l10n,
      cycle: _cycle,
      where1: _where1.text.trim(),
      hour: _hour.text.trim().isEmpty ? '0' : _hour.text.trim(),
      minute: _minute.text.trim().isEmpty ? '0' : _minute.text.trim(),
      week: _weekday,
    );
  }

  Widget _scheduleFields(AppLocalizations l10n) {
    final gap = const SizedBox(width: 10);
    switch (_cycle) {
      case 'minute-n':
        return _Field(
          controller: _where1,
          label: l10n.baota_cronIntervalMinutes,
          placeholder: '1-59',
          keyboardType: TextInputType.number,
        );
      case 'hour-n':
        return Row(
          children: [
            Expanded(
              child: _Field(
                controller: _where1,
                label: l10n.baota_cronIntervalHours,
                placeholder: '1-23',
                keyboardType: TextInputType.number,
              ),
            ),
            gap,
            Expanded(
              child: _Field(
                controller: _minute,
                label: l10n.baota_cronMinute,
                placeholder: '0-59',
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        );
      case 'hour':
        return _Field(
          controller: _minute,
          label: l10n.baota_cronMinute,
          placeholder: '0-59',
          keyboardType: TextInputType.number,
        );
      case 'day':
        return Row(
          children: [
            Expanded(
              child: _Field(
                controller: _hour,
                label: l10n.baota_cronHour,
                placeholder: '0-23',
                keyboardType: TextInputType.number,
              ),
            ),
            gap,
            Expanded(
              child: _Field(
                controller: _minute,
                label: l10n.baota_cronMinute,
                placeholder: '0-59',
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        );
      case 'day-n':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Field(
                    controller: _where1,
                    label: l10n.baota_cronIntervalDays,
                    placeholder: '1-31',
                    keyboardType: TextInputType.number,
                  ),
                ),
                gap,
                Expanded(
                  child: _Field(
                    controller: _hour,
                    label: l10n.baota_cronHour,
                    placeholder: '0-23',
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _minute,
              label: l10n.baota_cronMinute,
              placeholder: '0-59',
              keyboardType: TextInputType.number,
            ),
          ],
        );
      case 'week':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.baota_cronWeekday,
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
                for (final weekday in const ['1', '2', '3', '4', '5', '6', '7'])
                  _WeekdayChip(
                    label: baotaCronWeekdayLabel(l10n, weekday),
                    selected: _weekday == weekday,
                    onTap: () => setState(() {
                      _weekday = weekday;
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _Field(
                    controller: _hour,
                    label: l10n.baota_cronHour,
                    placeholder: '0-23',
                    keyboardType: TextInputType.number,
                  ),
                ),
                gap,
                Expanded(
                  child: _Field(
                    controller: _minute,
                    label: l10n.baota_cronMinute,
                    placeholder: '0-59',
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
          ],
        );
      case 'month':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Field(
                    controller: _where1,
                    label: l10n.baota_cronMonthDay,
                    placeholder: '1-31',
                    keyboardType: TextInputType.number,
                  ),
                ),
                gap,
                Expanded(
                  child: _Field(
                    controller: _hour,
                    label: l10n.baota_cronHour,
                    placeholder: '0-23',
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _minute,
              label: l10n.baota_cronMinute,
              placeholder: '0-59',
              keyboardType: TextInputType.number,
            ),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }

  List<_BackupOption> _buildTargetOptions(
    Iterable<(String, String)> items,
  ) {
    final options = <_BackupOption>[];
    final seen = <String>{};
    for (final item in items) {
      final name = item.$1.trim();
      if (name.isEmpty || !seen.add(name)) continue;
      options.add(
        _BackupOption(value: name, label: name, subtitle: item.$2.trim()),
      );
    }
    for (final value in _targets) {
      if (value == 'ALL' || !seen.add(value)) continue;
      options.add(_BackupOption(value: value, label: value));
    }
    return options;
  }

  Widget _backupTargetField(AppLocalizations l10n) {
    final isSite = _kind == 'site';
    final label = isSite ? l10n.baota_cronSiteName : l10n.baota_cronDatabaseName;
    final hint = isSite
        ? l10n.baota_cronSiteSelectHint
        : l10n.baota_cronDatabaseSelectHint;
    final allLabel = isSite
        ? l10n.baota_cronBackupAllSites
        : l10n.baota_cronBackupAllDatabases;
    final emptyLabel = isSite
        ? l10n.baota_cronSiteEmpty
        : l10n.baota_cronDatabaseEmpty;
    Widget picker({
      List<_BackupOption> options = const [],
      bool loading = false,
      String? error,
      VoidCallback? onRetry,
    }) {
      return _BackupTargetMultiSelect(
        label: label,
        placeholder: hint,
        allLabel: allLabel,
        options: options,
        selected: _targets,
        expanded: _targetExpanded,
        loading: loading,
        loadingLabel: l10n.common_loading,
        emptyLabel: emptyLabel,
        error: error,
        retryLabel: l10n.common_retry,
        onRetry: onRetry,
        onToggleExpanded: () =>
            setState(() => _targetExpanded = !_targetExpanded),
        onToggleAll: _toggleAllTargets,
        onToggleOption: _toggleTarget,
        onRemove: _removeTarget,
      );
    }

    if (isSite) {
      final async = ref.watch(baotaSitesProvider(widget.serverId));
      return async.when(
        loading: () => picker(loading: true),
        error: (error, _) => picker(
          error: '$error',
          onRetry: () =>
              ref.invalidate(baotaSitesProvider(widget.serverId)),
        ),
        data: (items) => picker(
          options: _buildTargetOptions([
            for (final item in items) (item.name, item.remark),
          ]),
        ),
      );
    }
    final async = ref.watch(baotaDatabasesProvider(widget.serverId));
    return async.when(
      loading: () => picker(loading: true),
      error: (error, _) => picker(
        error: '$error',
        onRetry: () =>
            ref.invalidate(baotaDatabasesProvider(widget.serverId)),
      ),
      data: (items) => picker(
        options: _buildTargetOptions([
          for (final item in items) (item.name, item.remark),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ActionSheetScaffold(
      isAdaptive: true,
      isFloating: true,
      maxHeightFactor: 0.92,
      panelHeader: _Header(
        title: widget.job == null ? l10n.baota_cronAdd : l10n.baota_cronEdit,
        subtitle: l10n.baota_cronTypeHint,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TypeGrid(
            selected: _kind,
            onSelected: _selectKind,
          ),
          const SizedBox(height: 14),
          _Field(
            controller: _name,
            label: l10n.baota_cronName,
            autofocus: widget.job == null,
          ),
          const SizedBox(height: 10),
          _CyclePicker(
            value: _cycle,
            onChanged: (cycle) => setState(() {
              _cycle = cycle;
              _error = null;
            }),
          ),
          const SizedBox(height: 10),
          _scheduleFields(l10n),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                TablerIcons.clock,
                size: 13,
                color: AppColors.secondaryLabel(context),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _schedulePreview(l10n),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_kind == 'toShell')
            _Field(
              controller: _command,
              label: l10n.baota_cronShellCommand,
              placeholder: l10n.baota_cronCommandHint,
              maxLines: 3,
            )
          else if (_kind == 'toUrl')
            _Field(
              controller: _command,
              label: l10n.baota_cronUrlAddress,
              placeholder: 'https://example.com/hook',
            )
          else if (_kind == 'toPython')
            _Field(
              controller: _command,
              label: l10n.baota_cronPythonScript,
              placeholder: 'python3 /www/scripts/task.py',
              maxLines: 3,
            )
          else if (_kind == 'rememory')
            Text(
              l10n.baota_cronRememoryHint,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: AppColors.secondaryLabel(context),
              ),
            )
          else ...[
            _backupTargetField(l10n),
            const SizedBox(height: 10),
            _Field(
              controller: _save,
              label: l10n.baota_cronSaveCount,
              keyboardType: TextInputType.number,
            ),
          ],
          const SizedBox(height: 10),
          _Field(controller: _note, label: l10n.baota_cronNote),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(
                fontSize: 11.5,
                color: CupertinoColors.systemRed,
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(vertical: 10),
              minimumSize: Size.zero,
              color: CupertinoColors.activeBlue.resolveFrom(context),
              borderRadius: BorderRadius.circular(10),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const CupertinoActivityIndicator(
                      radius: 9,
                      color: CupertinoColors.white,
                    )
                  : Text(
                      l10n.common_save,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: CupertinoColors.white,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 4),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 8),
            minimumSize: Size.zero,
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: Text(
              l10n.common_cancel,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      minimumSize: Size.zero,
      color: selected
          ? CupertinoColors.activeBlue.resolveFrom(context)
          : AppColors.tertiaryBackground(context).withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(8),
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: compact ? 10.5 : 11,
          fontWeight: FontWeight.w600,
          color: selected
              ? CupertinoColors.white
              : AppColors.secondaryLabel(context),
        ),
      ),
    );
  }
}

class _WeekdayChip extends StatelessWidget {
  const _WeekdayChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _OptionChip(
      label: label,
      selected: selected,
      onTap: onTap,
      compact: true,
    );
  }
}

class _BackupOption {
  const _BackupOption({
    required this.value,
    required this.label,
    this.subtitle = '',
  });

  final String value;
  final String label;
  final String subtitle;
}

class _BackupTargetMultiSelect extends StatelessWidget {
  const _BackupTargetMultiSelect({
    required this.label,
    required this.placeholder,
    required this.allLabel,
    required this.options,
    required this.selected,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onToggleAll,
    required this.onToggleOption,
    required this.onRemove,
    this.loading = false,
    this.loadingLabel = '',
    this.emptyLabel,
    this.error,
    this.retryLabel,
    this.onRetry,
  });

  final String label;
  final String placeholder;
  final String allLabel;
  final List<_BackupOption> options;
  final Set<String> selected;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onToggleAll;
  final ValueChanged<String> onToggleOption;
  final ValueChanged<String> onRemove;
  final bool loading;
  final String loadingLabel;
  final String? emptyLabel;
  final String? error;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final hasAll = selected.contains('ALL');
    final optionValues = {for (final option in options) option.value};
    final extraSelected = [
      for (final value in selected)
        if (value != 'ALL' && !optionValues.contains(value)) value,
    ];
    final chips = <Widget>[
      if (hasAll)
        _chip(context, allLabel, () => onRemove('ALL'))
      else ...[
        for (final option in options)
          if (selected.contains(option.value))
            _chip(context, option.label, () => onRemove(option.value)),
        for (final value in extraSelected)
          _chip(context, value, () => onRemove(value)),
      ],
    ];
    final field = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggleExpanded,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            Expanded(
              child: chips.isEmpty
                  ? Text(
                      placeholder,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    )
                  : Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: chips,
                    ),
            ),
            const SizedBox(width: 6),
            Icon(
              expanded ? TablerIcons.chevron_up : TablerIcons.chevron_down,
              size: 16,
              color: AppColors.secondaryLabel(context),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 5),
        field,
        if (expanded) ...[
          const SizedBox(height: 4),
          Container(
            decoration: BoxDecoration(
              color: AppColors.secondaryBackground(context),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: AppColors.separator(context).withValues(alpha: 0.2),
                width: 0.5,
              ),
            ),
            constraints: const BoxConstraints(maxHeight: 220),
            child: _panel(context),
          ),
        ],
      ],
    );
  }

  Widget _panel(BuildContext context) {
    if (loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CupertinoActivityIndicator(radius: 7),
            const SizedBox(width: 8),
            Text(
              loadingLabel,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
        ),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                error!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: CupertinoColors.systemRed,
                ),
              ),
            ),
            if (onRetry != null)
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                onPressed: onRetry,
                child: Text(
                  retryLabel ?? '',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      );
    }
    if (options.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Text(
          emptyLabel ?? '',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _row(
            context,
            label: allLabel,
            selected: selected.contains('ALL'),
            onTap: onToggleAll,
          ),
          for (final option in options) ...[
            Container(
              height: 0.5,
              color: AppColors.separator(context).withValues(alpha: 0.12),
            ),
            _row(
              context,
              label: option.label,
              subtitle: option.subtitle,
              selected: selected.contains(option.value),
              onTap: () => onToggleOption(option.value),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String text, VoidCallback onRemove) {
    final blue = CupertinoColors.activeBlue.resolveFrom(context);
    return Container(
      padding: const EdgeInsets.only(left: 6, right: 2, top: 3, bottom: 3),
      decoration: BoxDecoration(
        color: blue.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: blue,
              ),
            ),
          ),
          const SizedBox(width: 2),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onRemove,
            child: Padding(
              padding: const EdgeInsets.all(1),
              child: Icon(
                TablerIcons.x,
                size: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
    String subtitle = '',
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected
                          ? CupertinoColors.activeBlue.resolveFrom(context)
                          : AppColors.label(context),
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (selected)
              Icon(
                TablerIcons.check,
                size: 16,
                color: CupertinoColors.activeBlue.resolveFrom(context),
              ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: CupertinoColors.systemOrange
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              TablerIcons.clock_plus,
              size: 18,
              color: CupertinoColors.systemOrange.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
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
    );
  }
}

class _TypeGrid extends StatelessWidget {
  const _TypeGrid({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = [
      ('toShell', l10n.baota_cronKindShell, TablerIcons.terminal),
      ('toUrl', l10n.baota_cronKindUrl, TablerIcons.link),
      ('toPython', l10n.baota_cronKindPython, TablerIcons.brand_python),
      ('rememory', l10n.baota_cronKindRememory, TablerIcons.battery),
      ('site', l10n.baota_cronKindSiteBackup, TablerIcons.world_www),
      ('database', l10n.baota_cronKindDatabaseBackup, TablerIcons.database),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  onPressed: () => onSelected(item.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: selected == item.$1
                          ? CupertinoColors.activeBlue
                                .resolveFrom(context)
                                .withValues(alpha: 0.12)
                          : AppColors.tertiaryBackground(
                              context,
                            ).withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected == item.$1
                            ? CupertinoColors.activeBlue.resolveFrom(context)
                            : AppColors.separator(
                                context,
                              ).withValues(alpha: 0.14),
                        width: selected == item.$1 ? 1 : 0.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          item.$3,
                          size: 15,
                          color: selected == item.$1
                              ? CupertinoColors.activeBlue.resolveFrom(context)
                              : AppColors.secondaryLabel(context),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            item.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: selected == item.$1
                                  ? CupertinoColors.activeBlue.resolveFrom(
                                      context,
                                    )
                                  : AppColors.label(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CyclePicker extends StatelessWidget {
  const _CyclePicker({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String label(String cycle) => baotaCronCycleLabel(l10n, cycle);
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
            for (final cycle in const [
              'minute-n',
              'hour',
              'hour-n',
              'day',
              'day-n',
              'week',
              'month',
            ])
              _OptionChip(
                label: label(cycle),
                selected: value == cycle,
                onTap: () => onChanged(cycle),
              ),
          ],
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.placeholder,
    this.maxLines = 1,
    this.keyboardType,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String? placeholder;
  final int maxLines;
  final TextInputType? keyboardType;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 5),
        CupertinoTextField(
          controller: controller,
          autofocus: autofocus,
          maxLines: maxLines,
          keyboardType: keyboardType,
          placeholder: placeholder,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(9),
          ),
          style: TextStyle(fontSize: 13, color: AppColors.label(context)),
        ),
      ],
    );
  }
}
