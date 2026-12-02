import 'package:flutter/cupertino.dart';

import '../components/frosted_scaffold.dart';
import 'panel_file_source.dart';
import 'panel_files_controller.dart';
import 'panel_files_overlay_menu.dart';
import 'panel_files_view.dart';

/// 独立打开的面板文件页（宝塔站点目录等）。
///
/// 与详情页里的文件标签共用 [PanelFilesView]；顶部导航栏右上角同样提供
/// 新建 / 上传 / 刷新菜单。
class PanelFilesPage extends StatefulWidget {
  const PanelFilesPage({
    super.key,
    required this.title,
    required this.source,
    required this.labels,
    this.rootLabel,
  });

  final String title;
  final PanelFileSource source;
  final PanelFilesLabels labels;
  final String? rootLabel;

  @override
  State<PanelFilesPage> createState() => _PanelFilesPageState();
}

class _PanelFilesPageState extends State<PanelFilesPage> {
  final PanelFilesController _controller = PanelFilesController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FrostedScaffold(
      title: widget.title,
      trailingBuilder: (isDark, isOverlapping) => PanelFilesMenuTrailing(
        controller: _controller,
        isDark: isDark,
        isOverlapping: isOverlapping,
      ),
      body: Padding(
        padding: EdgeInsets.only(
          top: FrostedScaffold.contentTopPadding(context) + 4,
        ),
        child: PanelFilesView(
          source: widget.source,
          controller: _controller,
          rootLabel: widget.rootLabel,
          labels: widget.labels,
        ),
      ),
    );
  }
}

/// 站点目录 / SSH 路径的通用打开入口。
Future<void> openPanelFilesPage(
  BuildContext context, {
  required String title,
  required PanelFileSource source,
  required PanelFilesLabels labels,
  String? rootLabel,
}) {
  return Navigator.of(context).push(
    CupertinoPageRoute<void>(
      builder: (_) => PanelFilesPage(
        title: title,
        source: source,
        labels: labels,
        rootLabel: rootLabel,
      ),
    ),
  );
}
