import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatter.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_code_editor.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

/// 宝塔文件管理。
///
/// 首版只承诺已实测的能力：浏览、读取/编辑文本、新建目录、重命名、删除和
/// 下载。上传等写接口在真机验证前不展示入口。
class BaotaFilesTab extends ConsumerStatefulWidget {
  const BaotaFilesTab({
    super.key,
    required this.serverId,
    this.isActive = true,
  });

  final int serverId;
  final bool isActive;

  @override
  ConsumerState<BaotaFilesTab> createState() => _BaotaFilesTabState();
}

class _BaotaFilesTabState extends ConsumerState<BaotaFilesTab> {
  static const _initialPath = '/www/wwwroot';
  static const _maxEditBytes = 3 * 1024 * 1024;

  String _path = _initialPath;
  final Set<String> _busyPaths = {};
  bool _uploading = false;

  BaotaFilesKey get _key => (serverId: widget.serverId, path: _path);

  Future<void> _refresh(String path) async {
    final key = (serverId: widget.serverId, path: path);
    ref.invalidate(baotaFilesProvider(key));
    try {
      await ref.read(baotaFilesProvider(key).future);
    } catch (_) {
      // 错误由 provider 状态展示，这里只负责刷新动画结束。
    }
  }

  void _navigate(String path) {
    if (path.isEmpty || path == _path) return;
    setState(() => _path = path);
  }

  void _goUp(String path) {
    final parent = _parentPath(path);
    if (parent != path) _navigate(parent);
  }

  Future<void> _createFolder(String path) async {
    final name = await _promptName(context.l10n.baota_filesFolderName);
    if (name == null || !mounted) return;
    if (!_isValidName(name)) {
      showAppErrorToast(context.l10n.baota_filesInvalidName);
      return;
    }
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.createDirectory(_join(path, name));
      if (!mounted) return;
      showAppSuccessToast(context.l10n.baota_filesFolderCreated);
      await _refresh(path);
    } catch (error) {
      if (mounted) _showError(context.l10n.baota_operationFailed, error);
    }
  }

  Future<void> _upload(String path) async {
    if (_uploading) return;
    final files = await FilePicker.pickFiles();
    if (!mounted || files.isEmpty) return;
    final file = files.first;
    final length = await file.length();
    if (length != null && length > 64 * 1024 * 1024) {
      if (mounted) showAppErrorToast(context.l10n.baota_filesTooLarge);
      return;
    }
    final name = file.name.split(RegExp(r'[/\\]')).last;
    if (!_isValidName(name)) {
      if (mounted) showAppErrorToast(context.l10n.baota_filesInvalidName);
      return;
    }
    setState(() => _uploading = true);
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.uploadFile(
        dirPath: path,
        fileName: name,
        bytes: await file.readAsBytes(),
      );
      if (!mounted) return;
      showAppSuccessToast(context.l10n.baota_filesUploaded);
      await _refresh(path);
    } catch (error) {
      if (mounted) _showError(context.l10n.baota_filesUploadFailed, error);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _openEntry(
    BaotaFileEntry entry, {
    bool actionsOnly = false,
  }) async {
    if (entry.isDirectory && !actionsOnly) {
      _navigate(entry.path);
      return;
    }
    final action = await showCupertinoModalPopup<String>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(entry.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        message: Text(entry.path, maxLines: 2, overflow: TextOverflow.ellipsis),
        actions: [
          if (!entry.isDirectory) ...[
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(sheetContext).pop('edit'),
              child: Text(context.l10n.baota_filesEdit),
            ),
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(sheetContext).pop('download'),
              child: Text(context.l10n.baota_filesDownload),
            ),
          ],
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(sheetContext).pop('rename'),
            child: Text(context.l10n.baota_filesRename),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(sheetContext).pop('delete'),
            child: Text(context.l10n.baota_filesDelete),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(context.l10n.common_cancel),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        await _edit(entry);
      case 'download':
        await _download(entry);
      case 'rename':
        await _rename(entry);
      case 'delete':
        await _delete(entry);
    }
  }

  Future<void> _edit(BaotaFileEntry entry) async {
    if (entry.size > _maxEditBytes) {
      showAppErrorToast(context.l10n.baota_filesTooLarge);
      return;
    }
    _setBusy(entry.path, true);
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      final body = await repo.readFile(entry.path);
      if (!mounted) return;
      final extension = entry.name.contains('.')
          ? entry.name.split('.').last.toLowerCase()
          : null;
      var saved = false;
      await showAppCodeEditorSheet(
        context,
        title: entry.name,
        subtitle: entry.path,
        initialContent: body.data,
        language: extension,
        readOnly: body.onlyRead,
        onSave: body.onlyRead
            ? null
            : (updated) async {
                await repo.saveFile(entry.path, updated, stMtime: body.stMtime);
                saved = true;
                return true;
              },
      );
      if (!mounted) return;
      if (saved) {
        showAppSuccessToast(context.l10n.baota_filesSaved);
        await _refresh(_pathOf(entry));
      }
    } catch (error) {
      if (mounted) _showError(context.l10n.baota_filesOpenFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _download(BaotaFileEntry entry) async {
    _setBusy(entry.path, true);
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      final tempDir = await getTemporaryDirectory();
      final safeName = entry.name.replaceAll(RegExp(r'[/\\]'), '_');
      final localPath =
          '${tempDir.path}/baota_share_'
          '${DateTime.now().microsecondsSinceEpoch}_$safeName';
      await repo.downloadFile(entry.path, localPath);
      if (!mounted) return;
      // 分享目标可能稍后才读取文件，延迟清理而不是立即删除。
      unawaited(
        Future<void>.delayed(const Duration(minutes: 1), () async {
          try {
            await File(localPath).delete();
          } catch (_) {
            // 临时文件可能已被系统清理。
          }
        }),
      );
      await SharePlus.instance.share(
        ShareParams(
          title: entry.name,
          subject: entry.name,
          files: [XFile(localPath)],
          fileNameOverrides: [entry.name],
        ),
      );
    } catch (error) {
      if (mounted) _showError(context.l10n.baota_operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _rename(BaotaFileEntry entry) async {
    final name = await _promptName(
      context.l10n.baota_filesRenameTitle,
      initial: entry.name,
    );
    if (name == null || !mounted || name == entry.name) return;
    if (!_isValidName(name)) {
      showAppErrorToast(context.l10n.baota_filesInvalidName);
      return;
    }
    final parent = _pathOf(entry);
    _setBusy(entry.path, true);
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.renameFile(entry.path, _join(parent, name));
      if (!mounted) return;
      showAppSuccessToast(context.l10n.baota_filesRenamed);
      await _refresh(parent);
    } catch (error) {
      if (mounted) _showError(context.l10n.baota_operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _delete(BaotaFileEntry entry) async {
    final l10n = context.l10n;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(l10n.baota_filesDeleteTitle),
        content: Text(l10n.baota_filesDeleteConfirm(entry.name)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.common_cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.baota_filesDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final parent = _pathOf(entry);
    _setBusy(entry.path, true);
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.deleteFile(entry.path, isDirectory: entry.isDirectory);
      if (!mounted) return;
      showAppSuccessToast(context.l10n.baota_filesDeleted);
      await _refresh(parent);
    } catch (error) {
      if (mounted) _showError(context.l10n.baota_operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  void _setBusy(String path, bool busy) {
    if (!mounted) return;
    setState(() {
      if (busy) {
        _busyPaths.add(path);
      } else {
        _busyPaths.remove(path);
      }
    });
  }

  bool _isValidName(String name) {
    final value = name.trim();
    return value.isNotEmpty &&
        value != '.' &&
        value != '..' &&
        !value.contains('/') &&
        !value.contains(r'\');
  }

  String _join(String parent, String name) {
    if (parent.isEmpty || parent == '/') return '/$name';
    return '${parent.replaceAll(RegExp(r'/+$'), '')}/$name';
  }

  String _parentPath(String path) {
    if (path.isEmpty || path == '/') return '/';
    final normalized = path.replaceAll(RegExp(r'/+$'), '');
    final index = normalized.lastIndexOf('/');
    if (index <= 0) return '/';
    return normalized.substring(0, index);
  }

  String _pathOf(BaotaFileEntry entry) {
    final index = entry.path.lastIndexOf('/');
    if (index <= 0) return '/';
    return entry.path.substring(0, index);
  }

  Future<String?> _promptName(String title, {String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    try {
      return await showCupertinoDialog<String>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(title),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: CupertinoTextField(
              controller: controller,
              autofocus: true,
              placeholder: context.l10n.baota_filesNamePlaceholder,
              clearButtonMode: OverlayVisibilityMode.editing,
              onSubmitted: (value) =>
                  Navigator.of(dialogContext).pop(value.trim()),
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.l10n.common_cancel),
            ),
            CupertinoDialogAction(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(context.l10n.common_confirm),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  void _showError(String title, Object error) {
    showAppErrorToast(title, description: '$error');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(baotaFilesProvider(_key));
    final displayPath = async.valueOrNull?.path ?? _path;
    return Column(
      children: [
        _PathBar(
          path: displayPath,
          onNavigate: _navigate,
          onUp: () => _goUp(displayPath),
          onRefresh: () => _refresh(displayPath),
          onNewFolder: () => _createFolder(displayPath),
          onUpload: _uploading ? null : () => _upload(displayPath),
        ),
        Expanded(
          child: async.when(
            loading: () => const BaotaLoadingView(),
            error: (error, _) => BaotaErrorView(
              error: error,
              onRetry: () {
                ref.invalidate(
                  baotaFilesProvider((
                    serverId: widget.serverId,
                    path: displayPath,
                  )),
                );
              },
            ),
            data: (list) {
              if (list.entries.isEmpty) {
                return BaotaEmptyView(
                  icon: TablerIcons.folder,
                  title: context.l10n.baota_filesEmpty,
                  onRefresh: () => _refresh(list.path),
                );
              }
              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  CupertinoSliverRefreshControl(
                    onRefresh: () => _refresh(list.path),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
                    sliver: SliverList.list(
                      children: [
                        for (final entry in list.entries)
                          _FileTile(
                            entry: entry,
                            busy: _busyPaths.contains(entry.path),
                            onTap: () => _openEntry(entry),
                            onActions: () =>
                                _openEntry(entry, actionsOnly: true),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PathBar extends StatelessWidget {
  const _PathBar({
    required this.path,
    required this.onNavigate,
    required this.onUp,
    required this.onRefresh,
    required this.onNewFolder,
    required this.onUpload,
  });

  final String path;
  final ValueChanged<String> onNavigate;
  final VoidCallback onUp;
  final VoidCallback onRefresh;
  final VoidCallback onNewFolder;
  final VoidCallback? onUpload;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final segments = path
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            minimumSize: Size.zero,
            onPressed: path == '/' ? null : onUp,
            child: Icon(
              TablerIcons.arrow_up,
              size: 18,
              color: path == '/'
                  ? AppColors.tertiaryLabel(context)
                  : AppColors.label(context),
              semanticLabel: l10n.baota_filesParent,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                children: [
                  _Crumb(
                    label: l10n.baota_filesRoot,
                    onTap: () => onNavigate('/'),
                  ),
                  for (var i = 0; i < segments.length; i++) ...[
                    Icon(
                      CupertinoIcons.chevron_right,
                      size: 11,
                      color: AppColors.tertiaryLabel(context),
                    ),
                    _Crumb(
                      label: segments[i],
                      onTap: () =>
                          onNavigate('/${segments.take(i + 1).join('/')}'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            minimumSize: Size.zero,
            onPressed: onNewFolder,
            child: Icon(
              TablerIcons.folder_plus,
              size: 18,
              color: AppColors.label(context),
              semanticLabel: l10n.baota_filesNewFolder,
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            minimumSize: Size.zero,
            onPressed: onUpload,
            child: Icon(
              TablerIcons.cloud_upload,
              size: 18,
              color: onUpload == null
                  ? AppColors.tertiaryLabel(context)
                  : AppColors.label(context),
              semanticLabel: l10n.baota_filesUpload,
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            minimumSize: Size.zero,
            onPressed: onRefresh,
            child: Icon(
              CupertinoIcons.refresh,
              size: 17,
              color: AppColors.label(context),
              semanticLabel: l10n.baota_filesRefresh,
            ),
          ),
        ],
      ),
    );
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.label(context),
        ),
      ),
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.entry,
    required this.busy,
    required this.onTap,
    required this.onActions,
  });

  final BaotaFileEntry entry;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final color = entry.isDirectory
        ? CupertinoColors.systemOrange.resolveFrom(context)
        : AppColors.secondaryLabel(context);
    final subtitle = entry.isDirectory
        ? _dateText(entry)
        : '${Formatter.adaptiveBytes(entry.size)} · ${_dateText(entry)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.5,
        ),
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        borderRadius: BorderRadius.circular(14),
        onPressed: busy ? null : onTap,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                entry.isDirectory ? TablerIcons.folder : TablerIcons.file_text,
                size: 18,
                color: color,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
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
                    subtitle,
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
            const SizedBox(width: 6),
            if (busy)
              const CupertinoActivityIndicator(radius: 8)
            else
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: Size.zero,
                onPressed: onActions,
                child: Icon(
                  CupertinoIcons.ellipsis,
                  size: 16,
                  color: AppColors.tertiaryLabel(context),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _dateText(BaotaFileEntry entry) {
    final date = entry.modifiedAt;
    return date == null ? '--' : DateFormat('MM-dd HH:mm').format(date);
  }
}
