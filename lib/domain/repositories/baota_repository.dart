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
}
