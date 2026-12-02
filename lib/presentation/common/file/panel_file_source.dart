import 'dart:convert';

import '../../../data/services/ssh/ssh_connection.dart';
import '../../../data/services/ssh/ssh_files.dart';
import '../../../domain/repositories/baota_repository.dart';

/// 宝塔与 SSH 共用的文件数据源。
///
/// 两个面板的文件 API 完全不同（宝塔走 `/files`，SSH 走 SFTP），界面只依赖
/// 这个接口，保证圆角、路径栏、空状态和操作菜单只实现一次。
abstract class PanelFileSource {
  String get initialPath;

  /// 可在线编辑的最大字节数；不同传输方式上限不同。
  int get maxEditBytes;

  /// 路径栏根节点名称。
  String get rootLabel;

  /// 根路径（SSH 的 home 是相对路径 `.`，宝塔是 `/`）。
  String get rootPath;

  /// 父目录；SSH 的相对路径不能简单按 `/` 截断。
  String parentPath(String path);

  /// 在当前目录下拼接子项名称。
  String joinPath(String parent, String name);

  /// 路径面包屑分段。
  List<String> segments(String path);

  /// 由面包屑分段构造可导航的路径。
  String absolutePath(List<String> segments);

  Future<PanelFileListing> list(String path);

  Future<PanelFileContent> read(String path);

  Future<void> save(String path, String content, {int? stMtime});

  Future<void> createDirectory(String path);

  /// 新建一个空文本文件。默认用保存接口写入空内容，两种传输方式都适用。
  Future<void> createFile(String path) => save(path, '');

  Future<void> delete(String path, {required bool isDirectory});

  Future<void> rename(String source, String target);

  /// 是否支持复制、压缩/解压、权限修改；不同传输方式能力不同。
  bool get supportsFileCopy => false;
  bool get supportsArchive => false;
  bool get supportsPermissions => false;

  /// 目标路径是否必须是绝对路径（宝塔接口只接受绝对路径）。
  bool get requiresAbsolutePaths => false;

  Future<void> copy(String source, String target) =>
      throw UnsupportedError('copy is not supported');

  Future<void> compress({
    required String dirPath,
    required List<String> names,
    required String archivePath,
  }) => throw UnsupportedError('compress is not supported');

  Future<void> extract({
    required String archivePath,
    required String targetDir,
  }) => throw UnsupportedError('extract is not supported');

  Future<void> setPermissions({
    required String path,
    required String mode,
    required String owner,
  }) => throw UnsupportedError('permissions are not supported');

  Future<void> upload({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  });

  Future<void> download(String remotePath, String savePath);
}

class PanelFileListing {
  const PanelFileListing({required this.path, required this.entries});

  final String path;
  final List<PanelFileEntry> entries;
}

class PanelFileEntry {
  const PanelFileEntry({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.isSymlink = false,
    this.size = 0,
    this.modifiedAt,
  });

  final String name;
  final String path;
  final bool isDirectory;

  /// 符号链接按链接本身处理，删除时不能对目录链接执行 rmdir。
  final bool isSymlink;
  final int size;
  final DateTime? modifiedAt;
}

class PanelFileContent {
  const PanelFileContent({required this.text, this.stMtime});

  final String text;
  final int? stMtime;
}

/// 校验复制/解压的目标路径，拒绝空路径、`.`、`..` 段和重复分隔符。
///
/// [absolute] 为 true 时（宝塔）还要求路径以单个 `/` 开头。
bool isValidPanelTargetPath(String value, {required bool absolute}) {
  final path = value.trim();
  if (path.isEmpty || path == '.' || path == '..') return false;
  if (path.split(RegExp(r'[/\\]')).contains('..')) return false;
  if (!absolute) return true;
  return path.startsWith('/') && !path.contains('//');
}

/// 宝塔文件数据源。
///
/// 仓库通过回调获取而不是持有 `Ref`：页面重建后旧的异步任务也不会继续
/// 使用已经失效的引用。
class BaotaPanelFileSource implements PanelFileSource {
  BaotaPanelFileSource(this._repository, {String initial = '/www/wwwroot'})
    : initialPath = initial;

  final Future<BaotaRepository> Function() _repository;

  @override
  final String initialPath;

  @override
  int get maxEditBytes => 3 * 1024 * 1024;

  @override
  String get rootLabel => '/';

  @override
  String get rootPath => '/';

  @override
  String parentPath(String path) {
    if (path.isEmpty || path == '/') return '/';
    final normalized = path.replaceAll(RegExp(r'/+$'), '');
    final index = normalized.lastIndexOf('/');
    if (index <= 0) return '/';
    return normalized.substring(0, index);
  }

  @override
  String joinPath(String parent, String name) {
    if (parent.isEmpty || parent == '/') return '/$name';
    return '${parent.replaceAll(RegExp(r'/+$'), '')}/$name';
  }

  @override
  List<String> segments(String path) => path
      .split('/')
      .where((segment) => segment.isNotEmpty)
      .toList(growable: false);

  @override
  String absolutePath(List<String> segments) =>
      segments.isEmpty ? '/' : '/${segments.join('/')}';

  @override
  Future<PanelFileListing> list(String path) async {
    final list = await (await _repository()).listFiles(path);
    return PanelFileListing(
      path: list.path,
      entries: [
        for (final entry in list.entries)
          PanelFileEntry(
            name: entry.name,
            path: entry.path,
            isDirectory: entry.isDirectory,
            size: entry.size,
            modifiedAt: entry.modifiedAt,
          ),
      ],
    );
  }

  @override
  Future<PanelFileContent> read(String path) async {
    final body = await (await _repository()).readFile(path);
    return PanelFileContent(text: body.data, stMtime: body.stMtime);
  }

  @override
  Future<void> save(String path, String content, {int? stMtime}) async {
    await (await _repository()).saveFile(path, content, stMtime: stMtime);
  }

  @override
  Future<void> createDirectory(String path) async {
    await (await _repository()).createDirectory(path);
  }

  @override
  Future<void> createFile(String path) async {
    await (await _repository()).saveFile(path, '');
  }

  @override
  Future<void> delete(String path, {required bool isDirectory}) async {
    await (await _repository()).deleteFile(path, isDirectory: isDirectory);
  }

  @override
  Future<void> rename(String source, String target) async {
    await (await _repository()).renameFile(source, target);
  }

  @override
  bool get supportsFileCopy => true;

  @override
  bool get supportsArchive => true;

  @override
  bool get supportsPermissions => true;

  @override
  bool get requiresAbsolutePaths => true;

  @override
  Future<void> copy(String source, String target) async {
    await (await _repository()).copyFile(source, target);
  }

  @override
  Future<void> compress({
    required String dirPath,
    required List<String> names,
    required String archivePath,
  }) async {
    await (await _repository()).compressFiles(
      dirPath: dirPath,
      names: names,
      archivePath: archivePath,
    );
  }

  @override
  Future<void> extract({
    required String archivePath,
    required String targetDir,
  }) async {
    await (await _repository()).extractArchive(
      archivePath: archivePath,
      targetDir: targetDir,
    );
  }

  @override
  Future<void> setPermissions({
    required String path,
    required String mode,
    required String owner,
  }) async {
    await (await _repository()).setFilePermissions(
      path: path,
      mode: mode,
      owner: owner,
    );
  }

  @override
  Future<void> upload({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  }) async {
    await (await _repository()).uploadFile(
      dirPath: dirPath,
      fileName: fileName,
      bytes: bytes,
    );
  }

  @override
  Future<void> download(String remotePath, String savePath) async {
    await (await _repository()).downloadFile(remotePath, savePath);
  }
}

/// SSH 文件数据源（SFTP）。
class SshPanelFileSource implements PanelFileSource {
  SshPanelFileSource(this._connection, {this.initialPath = '.'});

  final Future<SshConnection> Function() _connection;

  @override
  final String initialPath;

  @override
  bool get supportsFileCopy => false;

  @override
  bool get supportsArchive => false;

  @override
  bool get supportsPermissions => false;

  @override
  bool get requiresAbsolutePaths => false;

  @override
  int get maxEditBytes => SshFileService.maxEditBytes;

  @override
  String get rootLabel => '.';

  @override
  String get rootPath => '.';

  // SFTP 初始目录是用户 home，用相对路径 `.` 表示；此时列表项路径
  // 也是相对的（如 `foo`）。不能用绝对路径规则截断，否则 `foo` 的父目录
  // 会被误判为根 `/`，重命名会把文件搬到文件系统根目录。
  @override
  String parentPath(String path) {
    if (path.isEmpty || path == '.' || path == '/') return '.';
    final normalized = path.replaceAll(RegExp(r'/+$'), '');
    final index = normalized.lastIndexOf('/');
    if (index < 0) return '.';
    if (index == 0) return '/';
    return normalized.substring(0, index);
  }

  @override
  String joinPath(String parent, String name) {
    if (parent.isEmpty || parent == '.') return name;
    if (parent == '/') return '/$name';
    return '${parent.replaceAll(RegExp(r'/+$'), '')}/$name';
  }

  @override
  List<String> segments(String path) {
    // `.` 是用户 home 的占位符，不应显示成面包屑的一段。
    if (path.isEmpty || path == '.') return const [];
    return sshPathSegments(path);
  }

  @override
  String absolutePath(List<String> segments) =>
      segments.isEmpty ? '.' : segments.join('/');

  final SshFileService _service = SshFileService();

  @override
  Future<PanelFileListing> list(String path) async {
    final files = await _service.list(await _connection(), path);
    return PanelFileListing(
      path: path,
      entries: [
        for (final file in files)
          PanelFileEntry(
            name: file.name,
            path: file.path,
            isDirectory: file.isDirectory,
            isSymlink: file.isSymlink,
            size: file.size,
            modifiedAt: file.modifiedAt,
          ),
      ],
    );
  }

  @override
  Future<PanelFileContent> read(String path) async {
    final bytes = await _service.readBytes(await _connection(), path);
    return PanelFileContent(text: utf8.decode(bytes, allowMalformed: true));
  }

  @override
  Future<void> save(String path, String content, {int? stMtime}) async {
    await _service.writeBytes(await _connection(), path, utf8.encode(content));
  }

  @override
  Future<void> createDirectory(String path) async {
    await _service.createDirectory(await _connection(), path);
  }

  @override
  Future<void> createFile(String path) async {
    await _service.writeBytes(await _connection(), path, const []);
  }

  @override
  Future<void> delete(String path, {required bool isDirectory}) async {
    await _service.delete(
      await _connection(),
      SshRemoteFile(
        name: path.split('/').last,
        path: path,
        isDirectory: isDirectory,
        isSymlink: false,
        size: 0,
        modifiedAt: null,
        permissions: '',
      ),
    );
  }

  @override
  Future<void> rename(String source, String target) async {
    await _service.rename(await _connection(), source, target);
  }

  @override
  Future<void> copy(String source, String target) async {
    throw UnsupportedError('copy is not supported over SFTP');
  }

  @override
  Future<void> compress({
    required String dirPath,
    required List<String> names,
    required String archivePath,
  }) async {
    throw UnsupportedError('compress is not supported over SFTP');
  }

  @override
  Future<void> extract({
    required String archivePath,
    required String targetDir,
  }) async {
    throw UnsupportedError('extract is not supported over SFTP');
  }

  @override
  Future<void> setPermissions({
    required String path,
    required String mode,
    required String owner,
  }) async {
    throw UnsupportedError('permissions are not supported over SFTP');
  }

  @override
  Future<void> upload({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  }) async {
    final target = dirPath.endsWith('/')
        ? '$dirPath$fileName'
        : '$dirPath/$fileName';
    await _service.uploadBytes(await _connection(), bytes, target);
  }

  @override
  Future<void> download(String remotePath, String savePath) async {
    await _service.downloadTo(await _connection(), remotePath, savePath);
  }
}
