import '../../data/dto/baota/baota_dto.dart';

/// 宝塔面板数据仓库。
///
/// UI 只依赖这个接口；底层 HTTP 路径、签名和表单字段由实现隐藏。
abstract interface class BaotaRepository {
  Future<BaotaOverview> getOverview();

  Future<List<BaotaSite>> listSites({String search = ''});

  Future<void> setSiteRunning(BaotaSite site, bool running);

  Future<List<BaotaDatabase>> listDatabases();

  Future<List<BaotaCronJob>> listCronJobs();

  Future<void> setCronEnabled(BaotaCronJob job, bool enabled);

  Future<List<BaotaDockerContainer>> listDockerContainers();

  Future<void> operateDockerContainer(
    BaotaDockerContainer container,
    String operation,
  );
}
