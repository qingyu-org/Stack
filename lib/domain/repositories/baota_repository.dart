import '../../data/dto/baota/baota_dto.dart';

/// 宝塔面板数据仓库。
///
/// UI 只依赖这个接口；底层 HTTP 路径、签名和表单字段由实现隐藏。
abstract interface class BaotaRepository {
  /// [fallbackHostname] 用于面板没有主机名接口时兜底显示，通常传服务器别名/地址。
  Future<BaotaOverview> getOverview({String fallbackHostname = ''});

  Future<List<BaotaSite>> listSites({String search = ''});

  Future<void> setSiteRunning(BaotaSite site, bool running);

  Future<void> deleteSite(BaotaSite site);

  Future<List<BaotaDatabase>> listDatabases();

  Future<List<BaotaCronJob>> listCronJobs();

  Future<void> setCronEnabled(BaotaCronJob job, bool enabled);

  Future<List<BaotaDockerContainer>> listDockerContainers();

  Future<void> operateDockerContainer(
    BaotaDockerContainer container,
    String operation,
  );

  Future<BaotaFileList> listFiles(String path);

  Future<BaotaFileBody> readFile(String path);

  Future<void> saveFile(String path, String content, {int? stMtime});

  Future<void> createDirectory(String path);

  Future<void> deleteFile(String path, {required bool isDirectory});

  Future<void> renameFile(String source, String target);

  Future<void> copyFile(String source, String target);

  Future<void> compressFiles({
    required String dirPath,
    required List<String> names,
    required String archivePath,
  });

  Future<void> extractArchive({
    required String archivePath,
    required String targetDir,
  });

  Future<void> setFilePermissions({
    required String path,
    required String mode,
    required String owner,
  });

  Future<void> downloadFile(String remotePath, String savePath);

  Future<void> uploadFile({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  });

  /// Nginx 防火墙概览；插件未安装或版本不提供接口时返回 `null`。
  Future<BaotaWafOverview?> getWafOverview();
}
