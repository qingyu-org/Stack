import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/services/ssh/ssh_connection_manager.dart';
import '../../../../data/services/ssh/ssh_keys.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';

/// 远端 `~/.ssh/authorized_keys` 管理。
class SshKeysPage extends ConsumerStatefulWidget {
  const SshKeysPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<SshKeysPage> createState() => _SshKeysPageState();
}

class _SshKeysPageState extends ConsumerState<SshKeysPage> {
  final SshKeysService _service = SshKeysService();
  SshAuthorizedKeys? _data;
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
      final data = await _service.load(connection);
      if (!mounted) return;
      setState(() {
        _data = data;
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
      showAppSuccessToast(context.l10n.ssh_keys_saved);
      await _load();
    } on SshKeysConflictException {
      if (mounted) {
        showAppErrorToast(context.l10n.ssh_keys_conflict);
        await _load();
      }
    } catch (error) {
      if (mounted) {
        showAppErrorToast(
          context.l10n.ssh_keys_loadFailed,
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

  Future<void> _add() async {
    final current = _data;
    if (current == null) return;
    final controller = TextEditingController();
    String? error;
    final line = await showCupertinoDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => CupertinoAlertDialog(
          title: Text(context.l10n.ssh_keys_add),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CupertinoTextField(
                  controller: controller,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 6,
                  placeholder: 'ssh-ed25519 AAAA... user@host',
                  style: const TextStyle(fontSize: 12),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    error!,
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
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.l10n.common_cancel),
            ),
            CupertinoDialogAction(
              onPressed: () {
                final value = controller.text.trim().replaceAll('\n', ' ');
                if (!_service.isValidPublicKey(value)) {
                  setDialogState(() => error = context.l10n.ssh_keys_invalid);
                  return;
                }
                Navigator.of(dialogContext).pop(value);
              },
              child: Text(context.l10n.common_save),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (line == null || !mounted) return;
    await _save([...current.lines, line], expected: current.lines);
  }

  Future<void> _delete(SshAuthorizedKey key) async {
    final l10n = context.l10n;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(l10n.ssh_keys_deleteTitle),
        content: Text(l10n.ssh_keys_deleteConfirm),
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
    final lines = [..._data!.lines];
    if (key.lineIndex < 0 || key.lineIndex >= lines.length) {
      await _load();
      return;
    }
    lines.removeAt(key.lineIndex);
    await _save(lines, busyLine: key.lineIndex, expected: _data!.lines);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.ssh_keys_title,
      trailingBuilder: (_, _) => CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        minimumSize: Size.zero,
        onPressed: _loading || _busy || _data == null || _error != null
            ? null
            : _add,
        child: Icon(
          CupertinoIcons.add,
          size: 21,
          color: AppColors.label(context),
          semanticLabel: l10n.ssh_keys_add,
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
                title: l10n.ssh_keys_loadFailed,
                subtitle: '$_error',
                actionLabel: l10n.common_retry,
                onAction: _load,
              ),
            )
          else if (_data == null || _data!.keys.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppEmptyState(
                icon: TablerIcons.key,
                title: l10n.ssh_keys_empty,
                subtitle: l10n.ssh_keys_backup,
                actionLabel: l10n.ssh_keys_add,
                onAction: _add,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
              sliver: SliverList.list(
                children: [
                  _KeysHint(path: _data!.path),
                  const SizedBox(height: 8),
                  for (final key in _data!.keys)
                    _KeyCard(
                      item: key,
                      busy: _busyLines.contains(key.lineIndex),
                      onDelete: () => _delete(key),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _KeysHint extends StatelessWidget {
  const _KeysHint({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${l10n.ssh_keys_path}: $path',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            l10n.ssh_keys_backup,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyCard extends StatelessWidget {
  const _KeyCard({
    required this.item,
    required this.busy,
    required this.onDelete,
  });

  final SshAuthorizedKey item;
  final bool busy;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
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
            child: Icon(TablerIcons.key, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.comment.isEmpty ? item.type : item.comment,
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
                  '${item.type} · ${item.shortKey}',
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
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: Size.zero,
              onPressed: onDelete,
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
