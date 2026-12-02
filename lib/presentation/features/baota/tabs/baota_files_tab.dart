import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../common/file/panel_file_source.dart';
import '../../../common/file/panel_files_controller.dart';
import '../../../common/file/panel_files_labels.dart';
import '../../../common/file/panel_files_view.dart';
import '../providers/baota_providers.dart';

/// 宝塔文件管理：共享文件视图 + 宝塔文件 API。
class BaotaFilesTab extends ConsumerWidget {
  const BaotaFilesTab({
    super.key,
    required this.serverId,
    this.isActive = true,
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
      source: BaotaPanelFileSource(
        () => ref.read(baotaRepositoryProvider(serverId).future),
      ),
      rootLabel: l10n.baota_filesRoot,
      labels: baotaFilesLabels(l10n),
    );
  }
}
