import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../common/file/panel_file_source.dart';
import '../../../common/file/panel_files_controller.dart';
import '../../../common/file/panel_files_labels.dart';
import '../../../common/file/panel_files_view.dart';
import '../../../../data/services/ssh/ssh_connection_manager.dart';

/// SSH 文件管理：共享文件视图 + SFTP 数据源。
class SshFilesTab extends ConsumerWidget {
  const SshFilesTab({
    super.key,
    required this.serverId,
    required this.isActive,
    this.controller,
  });

  final int serverId;
  final bool isActive;
  final PanelFilesController? controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return PanelFilesView(
      isActive: isActive,
      controller: controller,
      source: SshPanelFileSource(
        () => ref.read(sshConnectionManagerProvider).get(serverId),
      ),
      rootLabel: l10n.ssh_files_home,
      labels: sshFilesLabels(l10n),
    );
  }
}
