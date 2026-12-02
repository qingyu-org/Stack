import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../common/file/panel_file_source.dart';
import '../../../common/file/panel_files_view.dart';
import '../providers/baota_providers.dart';

/// 宝塔文件管理：共享文件视图 + 宝塔文件 API。
class BaotaFilesTab extends ConsumerWidget {
  const BaotaFilesTab({
    super.key,
    required this.serverId,
    this.isActive = true,
  });

  final int serverId;
  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return PanelFilesView(
      isActive: isActive,
      source: BaotaPanelFileSource(
        () => ref.read(baotaRepositoryProvider(serverId).future),
      ),
      rootLabel: l10n.baota_filesRoot,
      labels: PanelFilesLabels(
        empty: l10n.baota_filesEmpty,
        loadFailed: l10n.baota_filesLoadFailed,
        edit: l10n.baota_filesEdit,
        download: l10n.baota_filesDownload,
        rename: l10n.baota_filesRename,
        delete: l10n.baota_filesDelete,
        newFolder: l10n.baota_filesNewFolder,
        upload: l10n.baota_filesUpload,
        refresh: l10n.baota_filesRefresh,
        folderName: l10n.baota_filesFolderName,
        renameTitle: l10n.baota_filesRenameTitle,
        namePlaceholder: l10n.baota_filesNamePlaceholder,
        invalidName: l10n.baota_filesInvalidName,
        folderCreated: l10n.baota_filesFolderCreated,
        uploaded: l10n.baota_filesUploaded,
        uploadFailed: l10n.baota_filesUploadFailed,
        renamed: l10n.baota_filesRenamed,
        deleted: l10n.baota_filesDeleted,
        saved: l10n.baota_filesSaved,
        openFailed: l10n.baota_filesOpenFailed,
        tooLarge: l10n.baota_filesTooLarge,
        deleteTitleFor: l10n.baota_filesDeleteTitle,
        deleteConfirmFor: l10n.baota_filesDeleteConfirm,
        operationFailed: l10n.baota_operationFailed,
        parent: l10n.baota_filesParent,
        root: l10n.baota_filesRoot,
      ),
    );
  }
}
