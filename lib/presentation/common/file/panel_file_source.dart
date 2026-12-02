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

  Future<PanelFileListing> list(String path);

  Future<PanelFileContent> read(String path);

  Future<void> save(String path, String content, {int? stMtime});

  Future<void> createDirectory(String path);

  Future<void> delete(String path, {required bool isDirectory});

  Future<void> rename(String source, String target);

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
    this.size = 0,
    this.modifiedAt,
  });

  final String name;
  final String path;
  final bool isDirectory;
  final int size;
  final DateTime? modifiedAt;
}

class PanelFileContent {
  const PanelFileContent({required this.text, this.stMtime});

  final String text;
  final int? stMtime;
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
  Future<void> delete(String path, {required bool isDirectory}) async {
    await (await _repository()).deleteFile(path, isDirectory: isDirectory);
  }

  @override
  Future<void> rename(String source, String target) async {
    await (await _repository()).renameFile(source, target);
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
