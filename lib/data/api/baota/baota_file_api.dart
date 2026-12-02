import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔文件管理接口。
///
/// 文件 API 全部走 `/files`，`action` 放在 query 中。路径使用面板侧的绝对
/// 路径；调用方负责校验用户输入，仓库层只负责转发。
class BaotaFileApi {
  const BaotaFileApi(this._client);

  final BaotaClient _client;

  static const filesPath = '/files';

  Future<BaotaFileList> listDir(
    String path, {
    int page = 1,
    int pageSize = 500,
  }) async {
    final data = await _client.post(filesPath, {
      'action': 'GetDir',
      'path': path,
      'p': page,
      'showRow': pageSize,
    }, true);
    if (data is! Map) {
      throw const ApiFormatException('宝塔目录列表返回格式异常');
    }
    return BaotaFileList.fromJson(Map<String, dynamic>.from(data));
  }

  Future<BaotaFileBody> getFileBody(String path) async {
    final data = await _client.post(filesPath, {
      'action': 'GetFileBody',
      'path': path,
    }, true);
    if (data is! Map) {
      throw const ApiFormatException('宝塔文件内容返回格式异常');
    }
    return BaotaFileBody.fromJson(Map<String, dynamic>.from(data));
  }

  Future<void> saveFileBody(
    String path,
    String content, {
    String encoding = 'utf-8',
    int? stMtime,
    bool force = false,
  }) async {
    await _client.post(filesPath, {
      'action': 'SaveFileBody',
      'path': path,
      'data': content,
      'encoding': encoding,
      if (stMtime != null) 'st_mtime': stMtime,
      if (force) 'force': 1,
    }, true);
  }

  Future<void> createDirectory(String path) async {
    await _client.post(filesPath, {'action': 'CreateDir', 'path': path}, true);
  }

  Future<void> createFile(String path) async {
    await _client.post(filesPath, {'action': 'CreateFile', 'path': path}, true);
  }

  Future<void> deleteEntry(String path, {required bool isDirectory}) async {
    await _client.post(filesPath, {
      'action': isDirectory ? 'DeleteDir' : 'DeleteFile',
      'path': path,
    }, true);
  }

  Future<void> rename(String source, String target) async {
    await _client.post(filesPath, {
      'action': 'MvFile',
      'sfile': source,
      'dfile': target,
      'rename': 1,
    }, true);
  }

  /// 复制文件或目录到 [target]；目标存在时由面板决定是否覆盖。
  Future<void> copy(String source, String target) async {
    await _client.post(filesPath, {
      'action': 'CopyFile',
      'sfile': source,
      'dfile': target,
    }, true);
  }

  /// 把 [dirPath] 下的 [names] 压缩为 [archivePath]。
  ///
  /// 面板的 Zip 是异步任务，接口返回成功后文件会在后台生成。
  Future<void> compress({
    required String dirPath,
    required List<String> names,
    required String archivePath,
    String format = 'zip',
  }) async {
    await _client.post(filesPath, {
      'action': 'Zip',
      'path': dirPath,
      'sfile': names.join(','),
      'dfile': archivePath,
      'z_type': format,
    }, true);
  }

  /// 解压 [archivePath] 到 [targetDir]。
  Future<void> extract({
    required String archivePath,
    required String targetDir,
  }) async {
    await _client.post(filesPath, {
      'action': 'UnZip',
      'sfile': archivePath,
      'dfile': targetDir,
    }, true);
  }

  /// 修改文件权限与属主（递归）。
  Future<void> setPermissions({
    required String path,
    required String mode,
    required String owner,
  }) async {
    await _client.post(filesPath, {
      'action': 'SetFileAccess',
      'filename': path,
      'access': mode,
      'user': owner,
    }, true);
  }

  /// 下载 [remotePath] 到本地 [savePath]。
  Future<void> download(String remotePath, String savePath) {
    return _client.downloadSigned(
      '/download',
      savePath,
      query: {'filename': remotePath},
    );
  }

  /// 上传本地文件内容到 [dirPath]。
  Future<void> upload({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  }) {
    return _client.uploadSigned(
      filesPath,
      dirPath: dirPath,
      fileName: fileName,
      bytes: bytes,
    );
  }
}
