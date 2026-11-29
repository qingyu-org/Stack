import '../../core/network/baota_client.dart';
import '../../domain/repositories/baota_repository.dart';
import '../api/baota/baota_cron_api.dart';
import '../api/baota/baota_database_api.dart';
import '../api/baota/baota_docker_api.dart';
import '../api/baota/baota_site_api.dart';
import '../api/baota/baota_system_api.dart';
import '../dto/baota/baota_dto.dart';

/// [BaotaRepository] 的默认实现。
class BaotaRepositoryImpl implements BaotaRepository {
  BaotaRepositoryImpl(BaotaClient client)
    : _systemApi = BaotaSystemApi(client),
      _siteApi = BaotaSiteApi(client),
      _databaseApi = BaotaDatabaseApi(client),
      _cronApi = BaotaCronApi(client),
      _dockerApi = BaotaDockerApi(client);

  final BaotaSystemApi _systemApi;
  final BaotaSiteApi _siteApi;
  final BaotaDatabaseApi _databaseApi;
  final BaotaCronApi _cronApi;
  final BaotaDockerApi _dockerApi;

  @override
  Future<BaotaOverview> getOverview() => _systemApi.getOverview();

  @override
  Future<List<BaotaSite>> listSites({String search = ''}) =>
      _siteApi.listSites(search: search);

  @override
  Future<void> setSiteRunning(BaotaSite site, bool running) =>
      _siteApi.setRunning(site, running);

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
}
