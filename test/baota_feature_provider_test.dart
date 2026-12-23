import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';
import 'package:featherstack/domain/repositories/baota_repository.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_providers.dart';

class _FakeBaotaRepository implements BaotaRepository {
  _FakeBaotaRepository({this.failOverview = false});

  final bool failOverview;

  @override
  Future<BaotaOverview> getOverview({String fallbackHostname = ''}) async {
    if (failOverview) throw StateError('overview unavailable');
    return const BaotaOverview(system: 'CentOS', cpuUsagePercent: 10);
  }

  @override
  Future<List<BaotaSite>> listSites({String search = ''}) async => const [
    BaotaSite(id: '1', name: 'site.test', status: '1'),
  ];

  @override
  Future<List<BaotaDatabase>> listDatabases() async => const [
    BaotaDatabase(id: '1', name: 'db', type: 'MySQL'),
  ];

  @override
  Future<List<BaotaCronJob>> listCronJobs() async => const [
    BaotaCronJob(id: '1', name: 'backup', status: '1'),
  ];

  @override
  Future<List<BaotaDockerContainer>> listDockerContainers() async => const [
    BaotaDockerContainer(id: '1', name: 'web', state: 'running'),
  ];

  @override
  Future<void> operateDockerContainer(
    BaotaDockerContainer container,
    String operation,
  ) async {}

  @override
  Future<void> deleteDockerContainer(BaotaDockerContainer container) async {}

  @override
  Future<void> setCronEnabled(BaotaCronJob job, bool enabled) async {}

  @override
  Future<void> setSiteRunning(BaotaSite site, bool running) async {}

  @override
  Future<void> deleteSite(BaotaSite site) async {}

  @override
  Future<BaotaFileList> listFiles(String path) async =>
      BaotaFileList(path: path, directories: const [], files: const []);

  @override
  Future<BaotaFileBody> readFile(String path) async =>
      const BaotaFileBody(data: '', size: 0);

  @override
  Future<void> saveFile(String path, String content, {int? stMtime}) async {}

  @override
  Future<void> createDirectory(String path) async {}

  @override
  Future<void> deleteFile(String path, {required bool isDirectory}) async {}

  @override
  Future<void> renameFile(String source, String target) async {}

  @override
  Future<void> copyFile(String source, String target) async {}

  @override
  Future<void> compressFiles({
    required String dirPath,
    required List<String> names,
    required String archivePath,
  }) async {}

  @override
  Future<void> extractArchive({
    required String archivePath,
    required String targetDir,
  }) async {}

  @override
  Future<void> setFilePermissions({
    required String path,
    required String mode,
    required String owner,
  }) async {}

  @override
  Future<void> downloadFile(String remotePath, String savePath) async {}

  @override
  Future<void> uploadFile({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  }) async {}

  @override
  Future<BaotaWafOverview?> getWafOverview() async => null;

  @override
  Future<BaotaWafConfig> getWafConfig() async => const BaotaWafConfig(
    enabled: false,
    logEnabled: false,
    rules: [],
    raw: {},
  );

  @override
  Future<BaotaWafLogPage> listWafLogs({
    int page = 1,
    int limit = 20,
    String keyword = '',
    String startTime = '',
    String endTime = '',
  }) async =>
      const BaotaWafLogPage(logs: [], total: 0, page: 1, hasMore: false);

  @override
  Future<void> setWafEnabled(bool enabled) async {}

  @override
  Future<void> setWafLogEnabled(bool enabled) async {}

  @override
  Future<void> setWafRuleEnabled(String key, bool enabled) async {}

  @override
  Future<void> setWafRuleStatus(String key, int statusCode) async {}

  @override
  Future<BaotaDockerContainerConfig> getDockerContainerConfig(
    String id,
  ) async => BaotaDockerContainerConfig(id: id);

  @override
  Future<void> createDockerContainer(BaotaDockerContainerConfig config) async {}

  @override
  Future<void> updateDockerContainer(BaotaDockerContainerConfig config) async {}
}

void main() {
  test('feature providers read from the Baota repository', () async {
    final container = ProviderContainer(
      overrides: [
        baotaRepositoryProvider.overrideWith(
          (ref, serverId) async => _FakeBaotaRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);

    final overview = await container.read(baotaOverviewProvider(7).future);
    final sites = await container.read(baotaSitesProvider(7).future);
    final databases = await container.read(baotaDatabasesProvider(7).future);
    final jobs = await container.read(baotaCronJobsProvider(7).future);
    final docker = await container.read(
      baotaDockerContainersProvider(7).future,
    );

    expect(overview.system, 'CentOS');
    expect(sites.single.name, 'site.test');
    expect(databases.single.name, 'db');
    expect(jobs.single.isEnabled, isTrue);
    expect(docker.single.isRunning, isTrue);
  });

  test('feature providers expose repository failures', () async {
    final container = ProviderContainer(
      overrides: [
        baotaRepositoryProvider.overrideWith(
          (ref, serverId) async => _FakeBaotaRepository(failOverview: true),
        ),
      ],
    );
    addTearDown(container.dispose);

    await expectLater(
      container.read(baotaOverviewProvider(7).future),
      throwsA(isA<StateError>()),
    );
  });
}
