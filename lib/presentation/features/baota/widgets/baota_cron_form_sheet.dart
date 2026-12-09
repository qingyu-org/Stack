import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/generated/app_localizations.dart';
import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../../data/dto/baota/baota_dto.dart';

String baotaCronCycleLabel(AppLocalizations l10n, String cycle) {
  return switch (cycle) {
    'minute-n' => l10n.baota_cronCycleMinute,
    'hour' => l10n.baota_cronCycleHour,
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

class BaotaCronDraft {
  const BaotaCronDraft({
    required this.kind,
    required this.name,
    required this.cycle,
    required this.where1,
    required this.command,
    required this.target,
    required this.note,
    required this.save,
  });

  final String kind;
  final String name;
  final String cycle;
  final String where1;
  final String command;
  final String target;
  final String note;
  final int save;
}

/// 计划任务表单：顶部先选任务类型，再显示该类型需要的字段。
class BaotaCronFormSheet extends StatefulWidget {
  const BaotaCronFormSheet({super.key, this.job, required this.onSubmit});

  final BaotaCronJob? job;
  final Future<void> Function(BaotaCronDraft draft) onSubmit;

  static Future<bool?> show(
    BuildContext context, {
    BaotaCronJob? job,
    required Future<void> Function(BaotaCronDraft draft) onSubmit,
  }) {
    return showActionSheet<bool>(
      context: context,
      useRootNavigator: true,
      expand: true,
      builder: (_) => BaotaCronFormSheet(job: job, onSubmit: onSubmit),
    );
  }

  @override
  State<BaotaCronFormSheet> createState() => _BaotaCronFormSheetState();
}

class _BaotaCronFormSheetState extends State<BaotaCronFormSheet> {
  static const _kinds = [
    'toShell',
    'toUrl',
    'toPython',
    'rememory',
    'site',
    'database',
  ];
  static const _cycles = ['minute-n', 'hour', 'day', 'day-n', 'week', 'month'];

  late final TextEditingController _name;
  late final TextEditingController _interval;
  late final TextEditingController _command;
  late final TextEditingController _target;
  late final TextEditingController _note;
  late final TextEditingController _save;
  late String _kind;
  late String _cycle;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final job = widget.job;
    _name = TextEditingController(text: job?.name ?? '');
    _interval = TextEditingController(text: job?.where1 ?? '');
    _command = TextEditingController(text: job?.command ?? '');
    _target = TextEditingController(text: job?.target ?? '');
    _note = TextEditingController(text: job?.note ?? '');
    _save = TextEditingController(text: '3');
    _kind = _kinds.contains(job?.shellType) ? job!.shellType : 'toShell';
    _cycle = _cycles.contains(job?.type) ? job!.type : 'day';
  }

  @override
  void dispose() {
    _name.dispose();
    _interval.dispose();
    _command.dispose();
    _target.dispose();
    _note.dispose();
    _save.dispose();
    super.dispose();
  }

  bool get _isBackup => _kind == 'site' || _kind == 'database';

  Future<void> _submit() async {
    final l10n = context.l10n;
    final name = _name.text.trim();
    final interval = int.tryParse(_interval.text.trim());
    final command = _command.text.trim();
    final target = _target.text.trim();
    final valid = switch (_cycle) {
      'minute-n' || 'day-n' => (interval ?? 0) >= 1,
      'hour' => interval != null && interval >= 0 && interval <= 59,
      'day' => interval != null && interval >= 0 && interval <= 23,
      'week' => interval != null && interval >= 1 && interval <= 7,
      'month' => interval != null && interval >= 1 && interval <= 31,
      _ => false,
    };
    final needsCommand =
        _kind == 'toShell' || _kind == 'toUrl' || _kind == 'toPython';
    if (name.isEmpty ||
        !valid ||
        (_isBackup ? target.isEmpty : (needsCommand && command.isEmpty))) {
      setState(() => _error = l10n.baota_cronInvalid);
      return;
    }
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
          where1: '${interval!}',
          command: command,
          target: target,
          note: _note.text.trim(),
          save: int.tryParse(_save.text.trim()) ?? 3,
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
            onSelected: (kind) => setState(() => _kind = kind),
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
            onChanged: (cycle) => setState(() => _cycle = cycle),
          ),
          const SizedBox(height: 10),
          _Field(
            controller: _interval,
            label: l10n.baota_cronInterval,
            placeholder: l10n.baota_cronIntervalHint,
            keyboardType: TextInputType.number,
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
            _Field(
              controller: _target,
              label: _kind == 'site'
                  ? l10n.baota_cronSiteName
                  : l10n.baota_cronDatabaseName,
              placeholder: l10n.baota_cronTargetHint,
            ),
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
              'day',
              'day-n',
              'week',
              'month',
            ])
              CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                minimumSize: Size.zero,
                color: value == cycle
                    ? CupertinoColors.activeBlue.resolveFrom(context)
                    : AppColors.tertiaryBackground(
                        context,
                      ).withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(8),
                onPressed: () => onChanged(cycle),
                child: Text(
                  label(cycle),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: value == cycle
                        ? CupertinoColors.white
                        : AppColors.secondaryLabel(context),
                  ),
                ),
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
