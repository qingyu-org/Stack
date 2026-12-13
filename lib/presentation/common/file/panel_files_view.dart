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
import '../../common/file/panel_files_controller.dart';
import '../../common/file/file_image_preview_page.dart';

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
    this.controller,
  });

  final PanelFileSource source;
  final bool isActive;

  /// 详情页右上角菜单通过这些操作控制文件视图。
  final PanelFilesController? controller;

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
    this.preview = 'Preview',
    this.download = 'Download',
    this.rename = 'Rename',
    this.delete = 'Delete',
    this.newFolder = 'New folder',
    this.newFile = 'New file',
    this.upload = 'Upload',
    this.refresh = 'Refresh',
    this.folderName = 'Folder name',
    this.fileName = 'File name',
    this.renameTitle = 'Rename',
    this.namePlaceholder = 'Name',
    this.invalidName = 'Invalid name',
    this.folderCreated = 'Folder created',
    this.fileCreated = 'File created',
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
    this.copy = 'Copy',
    this.copyTo = 'Copy to',
    this.targetPath = 'Target path',
    this.compress = 'Compress',
    this.archiveName = 'Archive name',
    this.extract = 'Extract',
    this.extractTo = 'Extract to',
    this.permissions = 'Permissions',
    this.mode = 'Mode',
    this.owner = 'Owner',
    this.copied = 'Copied',
    this.compressed = 'Compression task started',
    this.extracted = 'Extraction started',
    this.permissionSaved = 'Permissions updated',
    this.move = 'Move',
    this.batchDeleteConfirmFor = _defaultBatchDeleteConfirm,
    this.batchDone = 'Done',
    this.batchPartial = 'Some items failed',
  });

  final String empty;
  final String loadFailed;
  final String edit;
  final String preview;
  final String download;
  final String rename;
  final String delete;
  final String newFolder;
  final String newFile;
  final String upload;
  final String refresh;
  final String folderName;
  final String fileName;
  final String renameTitle;
  final String namePlaceholder;
  final String invalidName;
  final String folderCreated;
  final String fileCreated;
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
  final String copy;
  final String copyTo;
  final String targetPath;
  final String compress;
  final String archiveName;
  final String extract;
  final String extractTo;
  final String permissions;
  final String mode;
  final String owner;
  final String copied;
  final String compressed;
  final String extracted;
  final String permissionSaved;
  final String move;
  final String Function(int count) batchDeleteConfirmFor;
  final String batchDone;
  final String batchPartial;
}

class _PanelFilesViewState extends ConsumerState<PanelFilesView>
    implements PanelFilesActions {
  late String _path = widget.source.initialPath;
  PanelFileListing? _listing;
  Object? _error;
  bool _loading = true;
  bool _uploading = false;
  bool _selectionMode = false;
  final Set<String> _selectedPaths = {};
  final Set<String> _busyPaths = {};
  int _loadToken = 0;

  PanelFilesLabels get _labels => widget.labels;

  @override
  void initState() {
    super.initState();
    widget.controller?.attach(this);
    _load(showLoading: true);
  }

  @override
  void didUpdateWidget(covariant PanelFilesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller?.detach(this);
      widget.controller?.attach(this);
    }
  }

  @override
  void dispose() {
    widget.controller?.detach(this);
    super.dispose();
  }

  @override
  Future<void> refresh() => _load(showLoading: true);

  @override
  Future<void> createFolder() => _createFolder();

  @override
  Future<void> createFile() => _createFile();

  @override
  Future<void> upload() => _upload();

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

  Future<void> _createFile() async {
    final name = await _promptName(_labels.fileName);
    if (name == null || !mounted) return;
    if (!_isValidName(name)) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    try {
      await widget.source.createFile(_join(_path, name));
      if (!mounted) return;
      showAppSuccessToast(_labels.fileCreated);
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
    final editable = _isEditable(entry);
    final action = await showAppChoiceSheet<String>(
      context,
      title: entry.name,
      subtitle: entry.path,
      actions: [
        if (editable || _isImage(entry.name))
          AppChoiceAction(
            label: _labels.preview,
            icon: TablerIcons.eye,
            value: 'preview',
          ),
        if (editable)
          AppChoiceAction(
            label: _labels.edit,
            icon: TablerIcons.pencil,
            value: 'edit',
          ),
        if (!entry.isDirectory)
          AppChoiceAction(
            label: _labels.download,
            icon: TablerIcons.download,
            value: 'download',
          ),
        if (widget.source.supportsFileCopy)
          AppChoiceAction(
            label: _labels.copy,
            icon: TablerIcons.copy,
            value: 'copy',
          ),
        if (widget.source.supportsArchive)
          AppChoiceAction(
            label: _labels.compress,
            icon: TablerIcons.file_zip,
            value: 'compress',
          ),
        if (widget.source.supportsArchive &&
            !entry.isDirectory &&
            _isArchive(entry.name))
          AppChoiceAction(
            label: _labels.extract,
            icon: TablerIcons.file_export,
            value: 'extract',
          ),
        if (widget.source.supportsPermissions)
          AppChoiceAction(
            label: _labels.permissions,
            icon: TablerIcons.lock_check,
            value: 'permissions',
          ),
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
      case 'preview':
        await _preview(entry);
      case 'edit':
        await _edit(entry);
      case 'download':
        await _download(entry);
      case 'copy':
        await _copy(entry);
      case 'compress':
        await _compress(entry);
      case 'extract':
        await _extract(entry);
      case 'permissions':
        await _permissions(entry);
      case 'rename':
        await _rename(entry);
      case 'delete':
        await _delete(entry);
    }
  }

  Future<void> _preview(PanelFileEntry entry) async {
    if (_isImage(entry.name)) {
      if (entry.size > 30 * 1024 * 1024) {
        showAppErrorToast(_labels.tooLarge);
        return;
      }
      _setBusy(entry.path, true);
      try {
        final tempDir = await getTemporaryDirectory();
        final safeName = entry.name.replaceAll(RegExp(r'[/\\]'), '_');
        final localPath =
            '${tempDir.path}/panel_preview_'
            '${DateTime.now().microsecondsSinceEpoch}_$safeName';
        await widget.source.download(entry.path, localPath);
        if (!mounted) return;
        await Navigator.of(context).push(
          CupertinoPageRoute<void>(
            builder: (_) => FileImagePreviewPage(
              title: entry.name,
              localPath: localPath,
            ),
          ),
        );
      } catch (error) {
        _showError(_labels.openFailed, error);
      } finally {
        _setBusy(entry.path, false);
      }
      return;
    }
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
      await showAppCodeEditorSheet(
        context,
        title: entry.name,
        subtitle: entry.path,
        initialContent: body.text,
        language: extension,
        readOnly: true,
      );
    } catch (error) {
      _showError(_labels.openFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  static bool _isImage(String name) {
    final extension = name.contains('.')
        ? name.split('.').last.toLowerCase()
        : '';
    return const {
      'jpg',
      'jpeg',
      'png',
      'gif',
      'webp',
      'bmp',
    }.contains(extension);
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
          await widget.source.save(entry.path, updated, stMtime: body.stMtime);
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

  Future<void> _copy(PanelFileEntry entry) async {
    final fallback = entry.isDirectory
        ? '${entry.path}_copy'
        : '${entry.path}.copy';
    final target = await _promptPath(_labels.copyTo, initial: fallback);
    if (target == null || target == entry.path || !mounted) return;
    if (!_isValidTargetPath(target)) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    _setBusy(entry.path, true);
    try {
      await widget.source.copy(entry.path, target);
      if (!mounted) return;
      showAppSuccessToast(_labels.copied);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _compress(PanelFileEntry entry) async {
    final name = await _promptName(
      _labels.archiveName,
      initial: '${entry.name}.zip',
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final archiveName = name.trim().toLowerCase().endsWith('.zip')
        ? name.trim()
        : '${name.trim()}.zip';
    if (!_isValidName(archiveName)) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    final parent = _parentPath(entry.path);
    final archivePath = _join(parent, archiveName);
    _setBusy(entry.path, true);
    try {
      await widget.source.compress(
        dirPath: parent,
        names: [entry.name],
        archivePath: archivePath,
      );
      if (!mounted) return;
      showAppSuccessToast(_labels.compressed);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _extract(PanelFileEntry entry) async {
    final target = await _promptPath(
      _labels.extractTo,
      initial: _parentPath(entry.path),
    );
    if (target == null || !mounted) return;
    if (!_isValidTargetPath(target)) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    _setBusy(entry.path, true);
    try {
      await widget.source.extract(
        archivePath: entry.path,
        targetDir: target.trim(),
      );
      if (!mounted) return;
      showAppSuccessToast(_labels.extracted);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  Future<void> _permissions(PanelFileEntry entry) async {
    final result = await _promptPermissions();
    if (result == null || !mounted) return;
    _setBusy(entry.path, true);
    try {
      await widget.source.setPermissions(
        path: entry.path,
        mode: result.mode,
        owner: result.owner,
      );
      if (!mounted) return;
      showAppSuccessToast(_labels.permissionSaved);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.operationFailed, error);
    } finally {
      _setBusy(entry.path, false);
    }
  }

  bool _isArchive(String name) {
    final lower = name.toLowerCase();
    return const [
      '.zip',
      '.tar',
      '.gz',
      '.tgz',
      '.rar',
      '.7z',
    ].any(lower.endsWith);
  }

  bool _isValidTargetPath(String value) => isValidPanelTargetPath(
    value,
    absolute: widget.source.requiresAbsolutePaths,
  );

  Future<String?> _promptPath(String title, {required String initial}) async {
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
              placeholder: _labels.targetPath,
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

  Future<({String mode, String owner})?> _promptPermissions() async {
    final modeController = TextEditingController(text: '755');
    final ownerController = TextEditingController(text: 'www');
    try {
      final confirmed = await showCupertinoDialog<bool>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(_labels.permissions),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CupertinoTextField(
                  controller: modeController,
                  autofocus: true,
                  placeholder: _labels.mode,
                ),
                const SizedBox(height: 8),
                CupertinoTextField(
                  controller: ownerController,
                  placeholder: _labels.owner,
                ),
              ],
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(context.l10n.common_cancel),
            ),
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(context.l10n.common_confirm),
            ),
          ],
        ),
      );
      if (confirmed != true) return null;
      final mode = modeController.text.trim();
      final owner = ownerController.text.trim();
      if (!RegExp(r'^[0-7]{3,4}$').hasMatch(mode) || owner.isEmpty) {
        if (mounted) showAppErrorToast(_labels.operationFailed);
        return null;
      }
      return (mode: mode, owner: owner);
    } finally {
      modeController.dispose();
      ownerController.dispose();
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

  void _enterSelection(PanelFileEntry entry) {
    setState(() {
      _selectionMode = true;
      _selectedPaths.add(entry.path);
    });
  }

  void _toggleSelection(PanelFileEntry entry) {
    setState(() {
      if (!_selectedPaths.add(entry.path)) {
        _selectedPaths.remove(entry.path);
      }
      if (_selectedPaths.isEmpty) _selectionMode = false;
    });
  }

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selectedPaths.clear();
    });
  }

  List<PanelFileEntry> _selectedEntries() {
    final entries = _listing?.entries ?? const <PanelFileEntry>[];
    return [
      for (final entry in entries)
        if (_selectedPaths.contains(entry.path)) entry,
    ];
  }

  Future<void> _batchDelete() async {
    final entries = _selectedEntries();
    if (entries.isEmpty) return;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(_labels.batchDeleteConfirmFor(entries.length)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.common_cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_labels.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    var success = 0;
    var failed = 0;
    for (final entry in entries) {
      try {
        await widget.source.delete(
          entry.path,
          isDirectory: entry.isDirectory,
        );
        success++;
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    _exitSelection();
    await _load(showLoading: true);
    if (!mounted) return;
    if (failed == 0) {
      showAppSuccessToast(context.l10n.files_batchDeleteSuccess(success));
    } else {
      showAppErrorToast(
        context.l10n.files_batchDeletePartialTitle,
        description: context.l10n.files_batchDeletePartialDescription(
          success,
          failed,
        ),
      );
    }
  }

  Future<void> _batchCompress() async {
    final entries = _selectedEntries();
    if (entries.isEmpty) return;
    final name = await _promptName(
      _labels.archiveName,
      initial: 'archive.zip',
    );
    if (name == null || !mounted) return;
    if (!_isValidName(name)) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    final archivePath = _join(_path, name);
    try {
      await widget.source.compress(
        dirPath: _path,
        names: entries.map((entry) => entry.name).toList(growable: false),
        archivePath: archivePath,
      );
      if (!mounted) return;
      _exitSelection();
      showAppSuccessToast(_labels.compressed);
      await _load(showLoading: true);
    } catch (error) {
      _showError(_labels.operationFailed, error);
    }
  }

  Future<void> _batchMove({required bool copy}) async {
    final entries = _selectedEntries();
    if (entries.isEmpty) return;
    final targetDir = await _promptName(
      _labels.targetPath,
      initial: _path,
    );
    if (targetDir == null || !mounted) return;
    if (!isValidPanelTargetPath(
      targetDir,
      absolute: widget.source.requiresAbsolutePaths,
    )) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    var success = 0;
    var failed = 0;
    for (final entry in entries) {
      final target = _join(targetDir, entry.name);
      try {
        if (copy) {
          await widget.source.copy(entry.path, target);
        } else {
          await widget.source.rename(entry.path, target);
        }
        success++;
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    _exitSelection();
    await _load(showLoading: true);
    if (!mounted) return;
    if (failed == 0) {
      showAppSuccessToast(
        copy ? _labels.copied : context.l10n.files_moveSuccess,
      );
    } else {
      showAppErrorToast(
        _labels.batchPartial,
        description: context.l10n.files_batchDeletePartialDescription(
          success,
          failed,
        ),
      );
    }
  }

  Future<void> _batchExtract() async {
    final entries = _selectedEntries()
        .where((entry) => !entry.isDirectory && _isArchive(entry.name))
        .toList(growable: false);
    if (entries.isEmpty) return;
    final targetDir = await _promptName(
      _labels.extractTo,
      initial: _path,
    );
    if (targetDir == null || !mounted) return;
    if (!isValidPanelTargetPath(
      targetDir,
      absolute: widget.source.requiresAbsolutePaths,
    )) {
      showAppErrorToast(_labels.invalidName);
      return;
    }
    var success = 0;
    var failed = 0;
    for (final entry in entries) {
      try {
        await widget.source.extract(
          archivePath: entry.path,
          targetDir: targetDir,
        );
        success++;
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    _exitSelection();
    showAppSuccessToast(
      failed == 0
          ? _labels.extracted
          : context.l10n.files_batchDeletePartialDescription(success, failed),
    );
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

  /// 只有文本类文件才显示「编辑」，避免对二进制文件弹出必然失败的编辑器。
  bool _isEditable(PanelFileEntry entry) {
    if (entry.isDirectory) return false;
    if (entry.name.startsWith('.')) return true;
    final extension = entry.name.contains('.')
        ? entry.name.split('.').last
        : '';
    return _textExtensions.contains(extension.toLowerCase());
  }

  bool _isValidName(String name) {
    final value = name.trim();
    return value.isNotEmpty &&
        value != '.' &&
        value != '..' &&
        !value.contains('/') &&
        !value.contains(r'\');
  }

  String _join(String parent, String name) =>
      widget.source.joinPath(parent, name);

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
        if (_selectionMode)
          _SelectionHeader(
            count: _selectedPaths.length,
            allSelected:
                _selectedPaths.length == (listing?.entries.length ?? 0) &&
                (listing?.entries.isNotEmpty ?? false),
            onToggleAll: () {
              final entries = listing?.entries ?? const <PanelFileEntry>[];
              setState(() {
                if (_selectedPaths.length == entries.length) {
                  _selectedPaths.clear();
                  _selectionMode = false;
                } else {
                  _selectedPaths
                    ..clear()
                    ..addAll(entries.map((entry) => entry.path));
                }
              });
            },
            onCancel: _exitSelection,
          )
        else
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
          onCreate: () =>
              showAppChoiceSheet<String>(
                context,
                title: _labels.newFolder,
                actions: [
                  AppChoiceAction(
                    label: _labels.newFolder,
                    icon: TablerIcons.folder_plus,
                    value: 'folder',
                  ),
                  AppChoiceAction(
                    label: _labels.newFile,
                    icon: TablerIcons.file_plus,
                    value: 'file',
                  ),
                ],
              ).then((value) {
                if (!mounted) return;
                if (value == 'folder') _createFolder();
                if (value == 'file') _createFile();
              }),
          createLabel: _labels.newFolder,
          onUpload: _uploading ? null : _upload,
          upLabel: _labels.parent,
          uploadLabel: _labels.upload,
          refreshLabel: _labels.refresh,
        ),
        Expanded(child: _buildBody(context, listing)),
        if (_selectionMode && _selectedPaths.isNotEmpty)
          _BatchActionBar(
            selectedCount: _selectedPaths.length,
            canArchive: widget.source.supportsArchive,
            canCopy: widget.source.supportsFileCopy,
            hasArchive: _selectedEntries().any((entry) => _isArchive(entry.name)),
            onDelete: _batchDelete,
            onCompress: _batchCompress,
            onCopy: () => _batchMove(copy: true),
            onMove: () => _batchMove(copy: false),
            onExtract: _batchExtract,
          ),
      ],
    );
  }

  Widget _buildBody(BuildContext context, PanelFileListing? listing) {
    if (_loading && listing == null) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          sliver: SliverList.list(
            children: [
              for (final entry in entries)
                _FileTile(
                  entry: entry,
                  busy: _busyPaths.contains(entry.path),
                  selectionMode: _selectionMode,
                  selected: _selectedPaths.contains(entry.path),
                  onTap: _selectionMode
                      ? () => _toggleSelection(entry)
                      : () => _openEntry(entry),
                  onLongPress: () => _enterSelection(entry),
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
    required this.selectionMode,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onActions,
  });

  final PanelFileEntry entry;
  final bool busy;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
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
      child: GestureDetector(
        onLongPress: busy
            ? null
            : selectionMode
            ? onTap
            : onLongPress,
        behavior: HitTestBehavior.opaque,
        child: CupertinoButton(
          padding: const EdgeInsets.fromLTRB(11, 9, 5, 9),
          borderRadius: BorderRadius.circular(14),
          onPressed: busy ? null : onTap,
          child: Row(
            children: [
              if (selectionMode)
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: Icon(
                    selected
                        ? CupertinoIcons.check_mark_circled_solid
                        : CupertinoIcons.circle,
                    size: 20,
                    color: selected
                        ? CupertinoColors.activeBlue.resolveFrom(context)
                        : AppColors.tertiaryLabel(context),
                  ),
                ),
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
              else if (!selectionMode)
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

String _defaultBatchDeleteConfirm(int count) => 'Delete $count items?';

class _SelectionHeader extends StatelessWidget {
  const _SelectionHeader({
    required this.count,
    required this.allSelected,
    required this.onToggleAll,
    required this.onCancel,
  });

  final int count;
  final bool allSelected;
  final VoidCallback onToggleAll;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      color: AppColors.background(context),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.files_selectedCount(count),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.label(context),
              ),
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            onPressed: onToggleAll,
            child: Text(
              allSelected
                  ? context.l10n.files_clearSelection
                  : context.l10n.files_selectAll,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: CupertinoColors.activeBlue,
              ),
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            onPressed: onCancel,
            child: Text(
              context.l10n.common_cancel,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: CupertinoColors.activeBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchActionBar extends StatelessWidget {
  const _BatchActionBar({
    required this.selectedCount,
    required this.canArchive,
    required this.canCopy,
    required this.hasArchive,
    required this.onDelete,
    required this.onCompress,
    required this.onCopy,
    required this.onMove,
    required this.onExtract,
  });

  final int selectedCount;
  final bool canArchive;
  final bool canCopy;
  final bool hasArchive;
  final VoidCallback onDelete;
  final VoidCallback onCompress;
  final VoidCallback onCopy;
  final VoidCallback onMove;
  final VoidCallback onExtract;

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      _BatchAction(
        icon: TablerIcons.trash,
        label: context.l10n.common_delete,
        destructive: true,
        onTap: onDelete,
      ),
      if (canArchive)
        _BatchAction(
          icon: TablerIcons.file_zip,
          label: context.l10n.baota_filesCompress,
          onTap: onCompress,
        ),
      if (canCopy) ...[
        _BatchAction(
          icon: TablerIcons.copy,
          label: context.l10n.baota_filesCopy,
          onTap: onCopy,
        ),
        _BatchAction(
          icon: TablerIcons.arrows_exchange_2,
          label: context.l10n.files_moveToTitle,
          onTap: onMove,
        ),
      ],
      if (canArchive && hasArchive)
        _BatchAction(
          icon: TablerIcons.file_export,
          label: context.l10n.baota_filesExtract,
          onTap: onExtract,
        ),
    ];
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.secondaryBackground(context).withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.separator(context).withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          children: [
            for (final action in actions) Expanded(child: action),
          ],
        ),
      ),
    );
  }
}

class _BatchAction extends StatelessWidget {
  const _BatchAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? CupertinoColors.systemRed.resolveFrom(context)
        : AppColors.label(context);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(vertical: 6),
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 可在应用内打开的文本类扩展名；压缩包、图片等交给下载流程。
const _textExtensions = {
  'txt',
  'md',
  'log',
  'conf',
  'ini',
  'sh',
  'py',
  'js',
  'ts',
  'json',
  'yaml',
  'yml',
  'html',
  'css',
  'php',
  'go',
  'sql',
  'env',
  'xml',
  'toml',
  'lock',
};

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
