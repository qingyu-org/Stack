import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/services/ssh/ssh_connection_manager.dart';
import '../../../../data/services/ssh/ssh_cron.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';

/// SSH 用户级 crontab 管理。
class SshCronPage extends ConsumerStatefulWidget {
  const SshCronPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<SshCronPage> createState() => _SshCronPageState();
}

class _SshCronPageState extends ConsumerState<SshCronPage> {
  final SshCronService _service = SshCronService();
  SshCronList? _list;
  Object? _error;
  bool _loading = true;
  bool _busy = false;
  final Set<int> _busyLines = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final connection = await ref
          .read(sshConnectionManagerProvider)
          .get(widget.serverId);
      final list = await _service.load(connection);
      if (!mounted) return;
      setState(() {
        _list = list;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _save(
    List<String> lines, {
    int? busyLine,
    required List<String> expected,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      if (busyLine != null) _busyLines.add(busyLine);
    });
    try {
      final connection = await ref
          .read(sshConnectionManagerProvider)
          .get(widget.serverId);
      await _service.save(connection, lines, expected: expected);
      if (!mounted) return;
      showAppSuccessToast(context.l10n.ssh_cron_saved);
      await _load();
    } on SshCronConflictException {
      if (mounted) {
        showAppErrorToast(context.l10n.ssh_cron_conflict);
        await _load();
      }
    } catch (error) {
      if (mounted) {
        showAppErrorToast(
          context.l10n.ssh_cron_loadFailed,
          description: '$error',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (busyLine != null) _busyLines.remove(busyLine);
        });
      }
    }
  }

  Future<void> _toggle(SshCronEntry entry, bool enabled) async {
    final list = _list;
    if (list == null) return;
    if (entry.lineIndex < 0 || entry.lineIndex >= list.lines.length) {
      await _load();
      return;
    }
    final lines = [...list.lines];
    lines[entry.lineIndex] = enabled
        ? _service.enabledLine(entry)
        : _service.disabledLine(entry);
    await _save(lines, busyLine: entry.lineIndex, expected: list.lines);
  }

  Future<void> _delete(SshCronEntry entry) async {
    final l10n = context.l10n;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(l10n.ssh_cron_deleteTitle),
        content: Text(l10n.ssh_cron_deleteConfirm(entry.command)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.common_cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.common_delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final lines = [..._list!.lines];
    if (entry.lineIndex < 0 || entry.lineIndex >= lines.length) {
      await _load();
      return;
    }
    lines.removeAt(entry.lineIndex);
    await _save(lines, expected: _list!.lines);
  }

  Future<void> _add() async {
    final current = _list;
    if (current == null) return;
    final draft = await showCupertinoDialog<_CronDraft>(
      context: context,
      builder: (_) => const _CronEditorDialog(),
    );
    if (draft == null || !mounted) return;
    final lines = [...current.lines, '${draft.expression} ${draft.command}'];
    await _save(lines, expected: current.lines);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.ssh_cron_title,
      trailingBuilder: (_, _) => CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        minimumSize: Size.zero,
        onPressed: _loading || _busy || _list == null || _error != null
            ? null
            : _add,
        child: Icon(
          CupertinoIcons.add,
          size: 21,
          color: AppColors.label(context),
          semanticLabel: l10n.ssh_cron_add,
        ),
      ),
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: FrostedScaffold.contentTopPadding(context) + 8,
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_error != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppEmptyState(
                icon: TablerIcons.alert_triangle,
                title: l10n.ssh_cron_loadFailed,
                subtitle: '$_error',
                actionLabel: l10n.common_retry,
                onAction: _load,
              ),
            )
          else if (_list == null || _list!.entries.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppEmptyState(
                icon: TablerIcons.clock,
                title: l10n.ssh_cron_empty,
                subtitle: l10n.ssh_cron_hint,
                actionLabel: l10n.ssh_cron_add,
                onAction: _add,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
              sliver: SliverList.list(
                children: [
                  _HintCard(text: l10n.ssh_cron_hint),
                  const SizedBox(height: 8),
                  for (final entry in _list!.entries)
                    _CronCard(
                      entry: entry,
                      busy: _busyLines.contains(entry.lineIndex),
                      onToggle: (value) => _toggle(entry, value),
                      onDelete: () => _delete(entry),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CronDraft {
  const _CronDraft(this.expression, this.command);
  final String expression;
  final String command;
}

class _CronEditorDialog extends StatefulWidget {
  const _CronEditorDialog();

  @override
  State<_CronEditorDialog> createState() => _CronEditorDialogState();
}

class _CronEditorDialogState extends State<_CronEditorDialog> {
  final _expression = TextEditingController();
  final _command = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _expression.dispose();
    _command.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    final expression = _expression.text.trim();
    final command = _command.text.trim();
    final parts = expression.split(RegExp(r'\s+'));
    if (parts.length != 5 ||
        parts.any((field) => !RegExp(r'^[\d*/,\-A-Za-z?]+$').hasMatch(field)) ||
        command.isEmpty) {
      setState(() => _error = l10n.ssh_cron_invalid);
      return;
    }
    Navigator.of(context).pop(_CronDraft(parts.join(' '), command));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return CupertinoAlertDialog(
      title: Text(l10n.ssh_cron_add),
      content: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoTextField(
              controller: _expression,
              autofocus: true,
              placeholder: '0 3 * * *',
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 8),
            CupertinoTextField(
              controller: _command,
              placeholder: l10n.ssh_cron_command,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(
                  fontSize: 12,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.common_cancel),
        ),
        CupertinoDialogAction(
          onPressed: _submit,
          child: Text(l10n.common_save),
        ),
      ],
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            TablerIcons.info_circle,
            size: 14,
            color: AppColors.tertiaryLabel(context),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CronCard extends StatelessWidget {
  const _CronCard({
    required this.entry,
    required this.busy,
    required this.onToggle,
    required this.onDelete,
  });

  final SshCronEntry entry;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final color = entry.enabled
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : AppColors.secondaryLabel(context);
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
                  entry.expression,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFamilyFallback: const ['Menlo', 'monospace'],
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  entry.command,
                  maxLines: 2,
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
            CupertinoSwitch(value: entry.enabled, onChanged: onToggle),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: Size.zero,
            onPressed: busy ? null : onDelete,
            child: Icon(
              TablerIcons.trash,
              size: 17,
              color: CupertinoColors.systemRed.resolveFrom(context),
            ),
          ),
        ],
      ),
    );
  }
}
