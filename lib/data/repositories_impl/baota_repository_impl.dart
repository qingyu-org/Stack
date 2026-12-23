import '../../core/network/baota_client.dart';
import '../../domain/repositories/baota_repository.dart';
import '../api/baota/baota_cron_api.dart';
import '../api/baota_api.dart';
import '../api/baota/baota_database_api.dart';
import '../api/baota/baota_docker_api.dart';
import '../api/baota/baota_file_api.dart';
import '../api/baota/baota_site_api.dart';
import '../api/baota/baota_system_api.dart';
import '../api/baota/baota_waf_api.dart';
import '../dto/baota/baota_dto.dart';

/// [BaotaRepository] 的默认实现。
class BaotaRepositoryImpl implements BaotaRepository {
  BaotaRepositoryImpl(BaotaClient client, {this.fallbackHostname = ''})
    : _systemApi = BaotaSystemApi(client),
      _siteApi = BaotaSiteApi(client),
      _databaseApi = BaotaDatabaseApi(client),
      _cronApi = BaotaCronApi(client),
      _dockerApi = BaotaDockerApi(client),
      _fileApi = BaotaFileApi(client),
      _wafApi = BaotaWafApi(BaotaApi(client));

  final BaotaSystemApi _systemApi;

  /// 面板没有主机名接口时用于概览兜底显示。
  final String fallbackHostname;
  final BaotaSiteApi _siteApi;
  final BaotaDatabaseApi _databaseApi;
  final BaotaCronApi _cronApi;
  final BaotaDockerApi _dockerApi;
  final BaotaFileApi _fileApi;
  final BaotaWafApi _wafApi;

  @override
  Future<BaotaOverview> getOverview({String fallbackHostname = ''}) =>
      _systemApi.getOverview(
        fallbackHostname: fallbackHostname.isNotEmpty
            ? fallbackHostname
            : this.fallbackHostname,
      );

  @override
  Future<List<BaotaSite>> listSites({String search = ''}) =>
      _siteApi.listSites(search: search);

  @override
  Future<void> setSiteRunning(BaotaSite site, bool running) =>
      _siteApi.setRunning(site, running);

  @override
  Future<void> deleteSite(BaotaSite site) => _siteApi.deleteSite(site);

  @override
  Future<List<BaotaDatabase>> listDatabases() => _databaseApi.listDatabases();

  @override
  Future<List<BaotaCronJob>> listCronJobs() => _cronApi.listCronJobs();

  @override
  Future<void> setCronEnabled(BaotaCronJob job, bool enabled) =>
      _cronApi.setEnabled(job, enabled);

  @override
  Future<List<BaotaDockerContainer>> listDockerContainers() =>
      _dockerApi.listContainers();

  @override
  Future<void> operateDockerContainer(
    BaotaDockerContainer container,
    String operation,
  ) => _dockerApi.operate(container, operation);

  @override
  Future<void> deleteDockerContainer(BaotaDockerContainer container) =>
      _dockerApi.deleteContainer(container);

  @override
  Future<BaotaDockerContainerConfig> getDockerContainerConfig(String id) =>
      _dockerApi.getContainerConfig(id);

  @override
  Future<void> createDockerContainer(BaotaDockerContainerConfig config) =>
      _dockerApi.createContainer(config);

  @override
  Future<void> updateDockerContainer(BaotaDockerContainerConfig config) =>
      _dockerApi.updateContainer(config);

  @override
  Future<BaotaFileList> listFiles(String path) => _fileApi.listDir(path);

  @override
  Future<BaotaFileBody> readFile(String path) => _fileApi.getFileBody(path);

  @override
  Future<void> saveFile(String path, String content, {int? stMtime}) =>
      _fileApi.saveFileBody(path, content, stMtime: stMtime);

  @override
  Future<void> createDirectory(String path) => _fileApi.createDirectory(path);

  @override
  Future<void> deleteFile(String path, {required bool isDirectory}) =>
      _fileApi.deleteEntry(path, isDirectory: isDirectory);

  @override
  Future<void> renameFile(String source, String target) =>
      _fileApi.rename(source, target);

  @override
  Future<void> copyFile(String source, String target) =>
      _fileApi.copy(source, target);

  @override
  Future<void> compressFiles({
    required String dirPath,
    required List<String> names,
    required String archivePath,
  }) => _fileApi.compress(
    dirPath: dirPath,
    names: names,
    archivePath: archivePath,
  );

  @override
  Future<void> extractArchive({
    required String archivePath,
    required String targetDir,
  }) => _fileApi.extract(archivePath: archivePath, targetDir: targetDir);

  @override
  Future<void> setFilePermissions({
    required String path,
    required String mode,
    required String owner,
  }) => _fileApi.setPermissions(path: path, mode: mode, owner: owner);

  @override
  Future<void> downloadFile(String remotePath, String savePath) =>
      _fileApi.download(remotePath, savePath);

  @override
  Future<void> uploadFile({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  }) => _fileApi.upload(dirPath: dirPath, fileName: fileName, bytes: bytes);

  @override
  Future<BaotaWafOverview?> getWafOverview() => _wafApi.getOverview();

  @override
  Future<BaotaWafConfig> getWafConfig() => _wafApi.getConfig();

  @override
  Future<BaotaWafLogPage> listWafLogs({
    int page = 1,
    int limit = 20,
    String keyword = '',
    String startTime = '',
    String endTime = '',
  }) => _wafApi.getLogs(
    page: page,
    limit: limit,
    keyword: keyword,
    startTime: startTime,
    endTime: endTime,
  );

  @override
  Future<void> setWafEnabled(bool enabled) => _wafApi.setEnabled(enabled);

  @override
  Future<void> setWafLogEnabled(bool enabled) => _wafApi.setLogEnabled(enabled);

  @override
  Future<void> setWafRuleEnabled(String key, bool enabled) =>
      _wafApi.setRuleEnabled(key, enabled);

  @override
  Future<void> setWafRuleStatus(String key, int statusCode) =>
      _wafApi.setRuleStatus(key, statusCode);
}
