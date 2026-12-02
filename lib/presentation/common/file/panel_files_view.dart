import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/localization/l10n_x.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatter.dart';
import '../../common/app_toast.dart';
import '../../common/components/app_code_editor.dart';
import '../../common/components/app_confirm_sheet.dart';
import '../../common/components/app_choice_sheet.dart';
import '../../common/components/app_empty_state.dart';
import '../../common/components/panel_file_path_bar.dart';
import '../../common/components/skeleton_item.dart';
import '../../common/file/panel_file_source.dart';

/// 宝塔与 SSH 共用的文件管理界面。
///
/// 文件 API 的差异由 [PanelFileSource] 吸收，这里只负责统一的路径栏、
/// 列表、编辑、上传、重命名和删除，避免两套页面各自维护视觉细节。
class PanelFilesView extends ConsumerStatefulWidget {
  const PanelFilesView({
    super.key,
    required this.source,
    this.isActive = true,
    this.rootLabel,
    this.labels = const PanelFilesLabels(),
  });

  final PanelFileSource source;
  final bool isActive;

  /// 路径栏最左侧的根目录名称；为空时使用源路径的根。
  final String? rootLabel;
  final PanelFilesLabels labels;

  @override
  ConsumerState<PanelFilesView> createState() => _PanelFilesViewState();
}

/// 文件页文案；宝塔和 SSH 的键名不同，集中由调用方映射。
class PanelFilesLabels {
  const PanelFilesLabels({
    this.empty = 'Empty directory',
    this.loadFailed = 'Failed to load directory',
    this.edit = 'Edit',
    this.download = 'Download',
    this.rename = 'Rename',
    this.delete = 'Delete',
    this.newFolder = 'New folder',
    this.upload = 'Upload',
    this.refresh = 'Refresh',
    this.folderName = 'Folder name',
    this.renameTitle = 'Rename',
    this.namePlaceholder = 'Name',
    this.invalidName = 'Invalid name',
    this.folderCreated = 'Folder created',
    this.uploaded = 'Uploaded',
    this.uploadFailed = 'Upload failed',
    this.renamed = 'Renamed',
    this.deleted = 'Deleted',
    this.saved = 'Saved',
    this.openFailed = 'Failed to open file',
    this.tooLarge = 'File is too large to edit',
    this.deleteTitleFor = 'Delete',
    this.deleteConfirmFor = _defaultDeleteConfirm,
    this.operationFailed = 'Operation failed',
    this.parent = 'Parent directory',
    this.root = '/',
  });

  final String empty;
  final String loadFailed;
  final String edit;
  final String download;
  final String rename;
  final String delete;
  final String newFolder;
  final String upload;
  final String refresh;
  final String folderName;
  final String renameTitle;
  final String namePlaceholder;
  final String invalidName;
  final String folderCreated;
  final String uploaded;
  final String uploadFailed;
  final String renamed;
  final String deleted;
  final String saved;
  final String openFailed;
  final String tooLarge;
  final String deleteTitleFor;
  final String Function(String name) deleteConfirmFor;
  final String operationFailed;
  final String parent;
  final String root;
}

class _PanelFilesViewState extends ConsumerState<PanelFilesView> {
  late String _path = widget.source.initialPath;
  PanelFileListing? _listing;
  Object? _error;
  bool _loading = true;
  bool _uploading = false;
  final Set<String> _busyPaths = {};
  int _loadToken = 0;

  PanelFilesLabels get _labels => widget.labels;

  @override
  void initState() {
    super.initState();
    _load(showLoading: true);
  }

  Future<void> _load({bool showLoading = false}) async {
    final token = ++_loadToken;
    if (showLoading && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final listing = await widget.source.list(_path);
      if (!mounted || token != _loadToken) return;
      setState(() {
        _listing = listing;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _navigate(String path) {
    if (path.isEmpty || path == _path) return;
    setState(() {
      _path = path;
      _listing = null;
    });
    _load(showLoading: true);
  }

  void _goUp() {
    final parent = _parentPath(_path);
    if (parent != _path) _navigate(parent);
  }

  Future<void> _createFolder() async {
    final name = await _promptName(_labels.folderName);
    if (name == null || !mounted) return;
    if (!_isValidName(name)) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    try {
      await widget.source.createDirectory(_join(_path, name));
      if (!mounted) return;
      showAppSuccessToast(_labels.folderCreated);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.operationFailed, error);
    }
  }

  Future<void> _upload() async {
    if (_uploading) return;
    final files = await FilePicker.pickFiles();
    if (!mounted || files.isEmpty) return;
    final file = files.first;
    final length = await file.length();
    if (length != null && length > 64 * 1024 * 1024) {
      if (mounted) showAppErrorToast(_labels.tooLarge);
      return;
    }
    final name = file.name.split(RegExp(r'[/\\]')).last;
    if (!_isValidName(name)) {
      if (mounted) showAppErrorToast(_labels.invalidName);
      return;
    }
    setState(() => _uploading = true);
    try {
      await widget.source.upload(
        dirPath: _path,
        fileName: name,
        bytes: await file.readAsBytes(),
      );
      if (!mounted) return;
      showAppSuccessToast(_labels.uploaded);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.uploadFailed, error);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _openEntry(
    PanelFileEntry entry, {
    bool actionsOnly = false,
  }) async {
    if (entry.isDirectory && !actionsOnly) {
      _navigate(entry.path);
      return;
    }
    final action = await showAppChoiceSheet<String>(
      context,
      title: entry.name,
      subtitle: entry.path,
      actions: [
        if (!entry.isDirectory) ...[
          AppChoiceAction(
            label: _labels.edit,
            icon: TablerIcons.pencil,
            value: 'edit',
          ),
          AppChoiceAction(
            label: _labels.download,
            icon: TablerIcons.download,
            value: 'download',
          ),
        ],
        AppChoiceAction(
          label: _labels.rename,
          icon: TablerIcons.edit,
          value: 'rename',
        ),
        AppChoiceAction(
          label: _labels.delete,
          icon: TablerIcons.trash,
          value: 'delete',
          destructive: true,
        ),
      ],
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

  Future<void> _edit(PanelFileEntry entry) async {
    if (entry.size > widget.source.maxEditBytes) {
      showAppErrorToast(_labels.tooLarge);
      return;
    }
    _setBusy(entry.path, true);
    try {
      final body = await widget.source.read(entry.path);
      if (!mounted) return;
      final extension = entry.name.contains('.')
          ? entry.name.split('.').last.toLowerCase()
          : null;
      var saved = false;
      await showAppCodeEditorSheet(
        context,
        title: entry.name,
        subtitle: entry.path,
        initialContent: body.text,
        language: extension,
        onSave: (updated) async {
          await widget.source.save(
            entry.path,
            updated,
            stMtime: body.stMtime,
          );
          saved = true;
          return true;
        },
      );
      if (!mounted) return;
      if (saved) {
        showAppSuccessToast(_labels.saved);
        await _load(showLoading: true);
      }
    } catch (error) {
      _showError(_labels.openFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _download(PanelFileEntry entry) async {
    _setBusy(entry.path, true);
    try {
      final tempDir = await getTemporaryDirectory();
      final safeName = entry.name.replaceAll(RegExp(r'[/\\]'), '_');
      final localPath =
          '${tempDir.path}/panel_share_'
          '${DateTime.now().microsecondsSinceEpoch}_$safeName';
      await widget.source.download(entry.path, localPath);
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
      _showError(_labels.operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _rename(PanelFileEntry entry) async {
    final name = await _promptName(_labels.renameTitle, initial: entry.name);
    if (name == null || !mounted || name == entry.name) return;
    if (!_isValidName(name)) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    _setBusy(entry.path, true);
    try {
      await widget.source.rename(
        entry.path,
        widget.source.joinPath(widget.source.parentPath(entry.path), name),
      );
      if (!mounted) return;
      showAppSuccessToast(_labels.renamed);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _delete(PanelFileEntry entry) async {
    final confirmed = await showAppConfirmSheet(
      context,
      title: _labels.deleteTitleFor,
      content: _labels.deleteConfirmFor(entry.name),
      icon: TablerIcons.trash,
      confirmText: _labels.delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _setBusy(entry.path, true);
    try {
      await widget.source.delete(
        entry.path,
        // 指向目录的符号链接要按链接删除，rmdir 会失败。
        isDirectory: entry.isDirectory && !entry.isSymlink,
      );
      if (!mounted) return;
      showAppSuccessToast(_labels.deleted);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.operationFailed, error);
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

  String _join(String parent, String name) => widget.source.joinPath(parent, name);

  String _parentPath(String path) => widget.source.parentPath(path);

  List<String> _segmentsOf(String path) => widget.source.segments(path);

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
              placeholder: _labels.namePlaceholder,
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
    if (!mounted) return;
    showAppErrorToast(title, description: '$error');
  }

  @override
  Widget build(BuildContext context) {
    final listing = _listing;
    final displayPath = listing?.path ?? _path;
    final segments = _segmentsOf(displayPath);
    return Column(
      children: [
        PanelFilePathBar(
          rootLabel: widget.rootLabel ?? widget.source.rootLabel,
          segments: segments,
          canGoUp: displayPath != widget.source.rootPath,
          onUp: _goUp,
          onRoot: () => _navigate(widget.source.rootPath),
          onSegment: (index) => _navigate(
            widget.source.absolutePath(segments.take(index + 1).toList()),
          ),
          onRefresh: () => _load(showLoading: true),
          onNewFolder: _createFolder,
          onUpload: _uploading ? null : _upload,
          upLabel: _labels.parent,
          newFolderLabel: _labels.newFolder,
          uploadLabel: _labels.upload,
          refreshLabel: _labels.refresh,
        ),
        Expanded(child: _buildBody(context, listing)),
      ],
    );
  }

  Widget _buildBody(BuildContext context, PanelFileListing? listing) {
    if (_loading && listing == null) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
        itemCount: 6,
        itemBuilder: (_, _) => const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: SkeletonItem(
            width: double.infinity,
            height: 58,
            borderRadius: 14,
          ),
        ),
      );
    }
    if (_error != null && listing == null) {
      return AppEmptyState(
        icon: TablerIcons.alert_triangle,
        title: _labels.loadFailed,
        subtitle: '$_error',
        actionLabel: context.l10n.common_retry,
        onAction: () => _load(showLoading: true),
      );
    }
    final entries = listing?.entries ?? const <PanelFileEntry>[];
    if (_error != null) {
      // 保留旧列表时也要提示刷新失败，避免用户以为看到的是最新数据。
      return Column(
        children: [
          _StaleErrorBanner(
            message: _labels.loadFailed,
            detail: '$_error',
            retryLabel: context.l10n.common_retry,
            onRetry: () => _load(showLoading: true),
          ),
          Expanded(child: _buildList(context, entries)),
        ],
      );
    }
    if (entries.isEmpty) {
      return AppEmptyState(
        icon: TablerIcons.folder,
        title: _labels.empty,
        actionLabel: _labels.refresh,
        onAction: () => _load(showLoading: true),
      );
    }
    return _buildList(context, entries);
  }

  Widget _buildList(BuildContext context, List<PanelFileEntry> entries) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: _load),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
          sliver: SliverList.list(
            children: [
              for (final entry in entries)
                _FileTile(
                  entry: entry,
                  busy: _busyPaths.contains(entry.path),
                  onTap: () => _openEntry(entry),
                  onActions: () => _openEntry(entry, actionsOnly: true),
                ),
            ],
          ),
        ),
      ],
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

  final PanelFileEntry entry;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final color = entry.isDirectory
        ? CupertinoColors.systemOrange.resolveFrom(context)
        : AppColors.secondaryLabel(context);
    final subtitle = entry.isDirectory
        ? _dateText(entry.modifiedAt)
        : '${Formatter.adaptiveBytes(entry.size)} · '
              '${_dateText(entry.modifiedAt)}';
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
        padding: const EdgeInsets.fromLTRB(11, 9, 5, 9),
        borderRadius: BorderRadius.circular(14),
        onPressed: busy ? null : onTap,
        child: Row(
          children: [
            Icon(
              entry.isDirectory ? TablerIcons.folder : _iconFor(entry.name),
              size: 19,
              color: color,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.label(context),
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (busy)
              const CupertinoActivityIndicator(radius: 8)
            else
              CupertinoButton(
                padding: const EdgeInsets.all(8),
                minimumSize: Size.zero,
                onPressed: onActions,
                child: Icon(
                  TablerIcons.dots_vertical,
                  size: 16,
                  color: AppColors.tertiaryLabel(context),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _dateText(DateTime? value) {
    if (value == null) return '';
    return DateFormat('MM-dd HH:mm').format(value);
  }

  IconData _iconFor(String name) {
    final extension = name.contains('.') ? name.split('.').last : '';
    return switch (extension.toLowerCase()) {
      'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'svg' => TablerIcons.photo,
      'zip' || 'tar' || 'gz' || '7z' || 'rar' => TablerIcons.file_zip,
      'sh' || 'py' || 'js' || 'ts' || 'dart' || 'php' => TablerIcons.file_code,
      _ => TablerIcons.file,
    };
  }
}

String _defaultDeleteConfirm(String name) => 'Delete "$name"?';

class _StaleErrorBanner extends StatelessWidget {
  const _StaleErrorBanner({
    required this.message,
    required this.detail,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String detail;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final color = CupertinoColors.systemOrange.resolveFrom(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(TablerIcons.alert_triangle, size: 14, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '$message · $detail',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: color),
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            onPressed: onRetry,
            child: Text(
              retryLabel,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
