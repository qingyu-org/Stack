import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../common/file/panel_file_source.dart';
import '../../../common/file/panel_files_view.dart';
import '../../../../data/services/ssh/ssh_connection_manager.dart';

/// SSH 文件管理：共享文件视图 + SFTP 数据源。
class SshFilesTab extends ConsumerWidget {
  const SshFilesTab({
    super.key,
    required this.serverId,
    required this.isActive,
  });

  final int serverId;
  final bool isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return PanelFilesView(
      isActive: isActive,
      source: SshPanelFileSource(
        () => ref.read(sshConnectionManagerProvider).get(serverId),
      ),
      rootLabel: l10n.ssh_files_home,
      labels: PanelFilesLabels(
        empty: l10n.ssh_files_empty,
        loadFailed: l10n.ssh_files_loadFailed,
        edit: l10n.ssh_files_edit,
        download: l10n.ssh_files_download,
        rename: l10n.ssh_files_rename,
        delete: l10n.ssh_files_delete,
        newFolder: l10n.ssh_files_newFolder,
        upload: l10n.ssh_files_upload,
        refresh: l10n.common_refresh,
        folderName: l10n.ssh_files_newFolder,
        renameTitle: l10n.ssh_files_rename,
        namePlaceholder: l10n.ssh_files_namePlaceholder,
        invalidName: l10n.ssh_files_invalidName,
        folderCreated: l10n.ssh_files_folderCreated,
        uploaded: l10n.ssh_files_uploaded,
        uploadFailed: l10n.ssh_files_actionFailed,
        renamed: l10n.ssh_files_renamed,
        deleted: l10n.ssh_files_deleted,
        saved: l10n.common_saved,
        openFailed: l10n.ssh_files_actionFailed,
        tooLarge: l10n.ssh_files_tooLarge,
        deleteTitleFor: l10n.ssh_files_deleteTitle,
        deleteConfirmFor: l10n.ssh_files_deleteConfirm,
        operationFailed: l10n.ssh_files_actionFailed,
        parent: l10n.common_back,
        root: l10n.ssh_files_home,
      ),
    );
  }
}
