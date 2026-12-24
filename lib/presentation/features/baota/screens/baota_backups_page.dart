import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_backup_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/download_progress_ring.dart';
import '../../../common/components/frosted_action_button.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';

/// 宝塔备份中心：查看、下载与恢复网站 / 数据库备份。
class BaotaBackupsPage extends ConsumerStatefulWidget {
  const BaotaBackupsPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaBackupsPage> createState() => _BaotaBackupsPageState();
}

class _BaotaBackupsPageState extends ConsumerState<BaotaBackupsPage> {
  List<BaotaBackup> _backups = const [];
  bool _loading = true;
  Object? _error;
  int _filter = 0; // 0 全部, 1 网站, 2 数据库
  String? _busyId;
  String? _downloadingId;
  double? _downloadProgress;

  String _errorDescription(Object error) {
    if (error is BaotaException) return error.message;
    if (error is AppNetworkException) return error.message;
    return '$error';
  }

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
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final backups = await BaotaBackupApi(client).listBackups();
      if (!mounted) return;
      setState(() {
        _backups = backups;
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

  List<BaotaBackup> get _filtered {
    return switch (_filter) {
      1 =>
        _backups
            .where((backup) => backup.kind == BaotaBackupKind.site)
            .toList(growable: false),
      2 =>
        _backups
            .where((backup) => backup.kind == BaotaBackupKind.database)
            .toList(growable: false),
      _ => _backups,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_backupTitle,
      trailingBuilder: (isDark, isOverlapping) => Semantics(
        button: true,
        label: l10n.common_refresh,
        child: FrostedActionButton(
          text: '',
          icon: TablerIcons.refresh,
          isDark: isDark,
          isOverlapping: isOverlapping,
          onTap: _load,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              FrostedScaffold.contentTopPadding(context) + 8,
              16,
              8,
            ),
            child: CupertinoSlidingSegmentedControl<int>(
              groupValue: _filter,
              onValueChanged: (value) {
                if (value == null) return;
                setState(() => _filter = value);
              },
              children: {
                0: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(l10n.baota_backupAll),
                ),
                1: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(l10n.baota_backupSite),
                ),
                2: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(l10n.baota_backupDatabase),
                ),
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: PanelListSkeleton(itemCount: 6, itemHeight: 72),
                  )
                : _error != null
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
                    child: AppEmptyState(
                      icon: TablerIcons.alert_triangle,
                      title: l10n.baota_backupLoadFailed,
                      subtitle: '$_error',
                      actionLabel: l10n.common_retry,
                      onAction: _load,
                    ),
                  )
                : _filtered.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
                    child: AppEmptyState(
                      icon: TablerIcons.database_off,
                      title: l10n.baota_backupEmpty,
                    ),
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    itemCount: _filtered.length,
                    itemBuilder: (context, index) {
                      final backup = _filtered[index];
                      return _BackupCard(
                        backup: backup,
                        busy: _busyId == backup.id,
                        downloading: _downloadingId == backup.id,
                        downloadProgress: _downloadingId == backup.id
                            ? _downloadProgress
                            : null,
                        onDownload: () => _download(backup),
                        onRestore: () => _restore(backup),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _download(BaotaBackup backup) async {
    if (_busyId != null) return;
    setState(() {
      _busyId = backup.id;
      _downloadingId = backup.id;
      _downloadProgress = null;
    });
    var lastPercent = -1;
    File? tempFile;
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final tempDir = await getTemporaryDirectory();
      final safeName = backup.name.replaceAll(RegExp(r'[/\\]'), '_');
      final fileName = safeName.isEmpty ? 'baota_backup.bin' : safeName;
      final tempPath =
          '${tempDir.path}/bt_backup_'
          '${DateTime.now().microsecondsSinceEpoch}_$safeName';
      final file = File(tempPath);
      tempFile = file;
      await BaotaBackupApi(client).downloadBackup(
        backup,
        tempPath,
        onReceiveProgress: (received, total) {
          if (!mounted || total <= 0) return;
          final next = (received / total).clamp(0.0, 1.0).toDouble();
          final percent = (next * 100).floor();
          if (percent == lastPercent) return;
          lastPercent = percent;
          setState(() => _downloadProgress = next);
        },
      );
      if (mounted) setState(() => _downloadProgress = 1.0);
      final bytes = await file.readAsBytes();
      final savedUri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: 'application/octet-stream',
      );
      if (!mounted) return;
      if (savedUri == null) return;
      showAppSuccessToast(
        context.l10n.baota_backupDownloaded,
        description: context.l10n.baota_backupSavedToDownloads,
      );
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: _errorDescription(error),
      );
    } finally {
      final file = tempFile;
      if (file != null) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _busyId = null;
          _downloadingId = null;
          _downloadProgress = null;
        });
      }
    }
  }

  Future<void> _restore(BaotaBackup backup) async {
    if (_busyId != null) return;
    final l10n = context.l10n;
    String target = '';
    if (backup.kind == BaotaBackupKind.database) {
      target = await _pickDatabase(backup.targetName);
    } else if (backup.kind == BaotaBackupKind.site) {
      target = await _pickSite(backup.targetName);
    } else {
      showAppErrorToast(l10n.baota_backupUnsupported);
      return;
    }
    if (target.isEmpty || !mounted) return;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_backupRestore,
      content: l10n.baota_backupRestoreConfirm(backup.name, target),
      confirmText: l10n.baota_backupRestore,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyId = backup.id);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final api = BaotaBackupApi(client);
      if (backup.kind == BaotaBackupKind.database) {
        await api.restoreDatabase(filePath: backup.path, databaseName: target);
      } else {
        await api.restoreSite(archivePath: backup.path, sitePath: target);
      }
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_backupRestoreStarted);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        l10n.baota_operationFailed,
        description: _errorDescription(error),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<String> _pickDatabase(String fallback) async {
    final databases = ref
        .read(baotaDatabasesProvider(widget.serverId))
        .valueOrNull;
    if (databases != null && databases.isNotEmpty) {
      final choice = await showAppChoiceSheet<String>(
        context,
        title: context.l10n.baota_backupTargetDatabase,
        actions: [
          for (final database in databases)
            AppChoiceAction(
              label: database.name,
              value: database.name,
              icon: TablerIcons.database,
            ),
        ],
      );
      if (choice != null) return choice;
    }
    return _promptText(
      context.l10n.baota_backupTargetDatabase,
      initial: fallback,
    );
  }

  Future<String> _pickSite(String fallback) async {
    final sites = ref.read(baotaSitesProvider(widget.serverId)).valueOrNull;
    if (sites != null && sites.isNotEmpty) {
      final choice = await showAppChoiceSheet<String>(
        context,
        title: context.l10n.baota_backupTargetSite,
        actions: [
          for (final site in sites)
            AppChoiceAction(
              label: site.name,
              value: site.path,
              icon: TablerIcons.world,
            ),
        ],
      );
      if (choice != null) return choice;
    }
    return _promptText(
      context.l10n.baota_backupTargetSite,
      initial: '/www/wwwroot/$fallback',
    );
  }

  Future<String> _promptText(String title, {String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    try {
      final result = await showCupertinoDialog<String>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(title),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: CupertinoTextField(
              controller: controller,
              autofocus: true,
              placeholder: title,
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
      return result?.trim() ?? '';
    } finally {
      controller.dispose();
    }
  }
}

class _BackupCard extends StatelessWidget {
  const _BackupCard({
    required this.backup,
    required this.busy,
    required this.downloading,
    required this.downloadProgress,
    required this.onDownload,
    required this.onRestore,
  });

  final BaotaBackup backup;
  final bool busy;
  final bool downloading;
  final double? downloadProgress;
  final VoidCallback onDownload;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDatabase = backup.kind == BaotaBackupKind.database;
    final color = isDatabase
        ? CupertinoColors.systemTeal.resolveFrom(context)
        : CupertinoColors.systemBlue.resolveFrom(context);
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              isDatabase ? TablerIcons.database : TablerIcons.world,
              size: 19,
              color: color,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  backup.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    isDatabase
                        ? l10n.baota_backupDatabase
                        : l10n.baota_backupSite,
                    if (backup.size.isNotEmpty) backup.size,
                    if (backup.addTime.isNotEmpty) backup.addTime,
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
          if (busy)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: downloading
                  ? DownloadProgressRing(
                      progress: downloadProgress,
                      size: 30,
                      strokeWidth: 2.8,
                      color: CupertinoColors.activeBlue.resolveFrom(context),
                    )
                  : const CupertinoActivityIndicator(radius: 8),
            )
          else ...[
            CupertinoButton(
              padding: const EdgeInsets.all(8),
              minimumSize: Size.zero,
              onPressed: onDownload,
              child: Icon(
                TablerIcons.download,
                size: 18,
                color: AppColors.secondaryLabel(context),
              ),
            ),
            CupertinoButton(
              padding: const EdgeInsets.all(8),
              minimumSize: Size.zero,
              onPressed: onRestore,
              child: Icon(
                TablerIcons.restore,
                size: 18,
                color: CupertinoColors.activeBlue.resolveFrom(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
