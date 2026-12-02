import 'package:flutter/foundation.dart';

/// [PanelFilesView] 的外部控制句柄。
///
/// 详情页的右上角菜单在文件视图之外，需要用它触发刷新、新建与上传；
/// 视图挂载时登记自己，卸载时解除，避免菜单持有失效的页面状态。
class PanelFilesController extends ChangeNotifier {
  PanelFilesActions? _owner;

  bool get isAttached => _owner != null;

  void attach(PanelFilesActions owner) {
    _owner = owner;
    notifyListeners();
  }

  void detach(PanelFilesActions owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    notifyListeners();
  }

  Future<void> refresh() async => _owner?.refresh();

  Future<void> createFolder() async => _owner?.createFolder();

  Future<void> createFile() async => _owner?.createFile();

  Future<void> upload() async => _owner?.upload();
}

/// 文件视图暴露给 [PanelFilesController] 的操作。
abstract class PanelFilesActions {
  Future<void> refresh();

  Future<void> createFolder();

  Future<void> createFile();

  Future<void> upload();
}
