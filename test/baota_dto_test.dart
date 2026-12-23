import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';

void main() {
  group('BaotaOverview parsing', () {
    test('reads numeric fields returned as strings and lists', () {
      final overview = BaotaOverview.fromResponses(
        {
          'system': 'Ubuntu 24.04',
          'hostname': 'prod-1',
          'cpuRealUsed': '12.5',
          'cpuNum': '8',
          'memTotal': '4096',
          'memRealUsed': '1024',
          'time': '3 days',
          'load': ['0.10', '0.20', '0.30'],
        },
        diskJson: [
          {
            'path': '/',
            'size': ['100.0', '0'],
            'used': ['40.0', '0'],
            'avail': ['60.0', '0'],
            'use': '40',
          },
        ],
        networkJson: {'up': '2048', 'down': 4096},
      );

      expect(overview.system, 'Ubuntu 24.04');
      expect(overview.hostname, 'prod-1');
      expect(overview.cpuUsagePercent, 12.5);
      expect(overview.cpuCores, 8);
      expect(overview.memoryTotalMb, 4096);
      expect(overview.memoryUsedMb, 1024);
      expect(overview.memoryUsedPercent, 25);
      expect(overview.load1, 0.10);
      expect(overview.load5, 0.20);
      expect(overview.load15, 0.30);
      expect(overview.disks, hasLength(1));
      expect(overview.disks.single.path, '/');
      expect(overview.disks.single.totalGb, 100);
      expect(overview.disks.single.usedPercent, 40);
      expect(overview.networkUpKb, 2048);
      expect(overview.networkDownKb, 4096);
    });

    test('merges load and live metrics from the GetNetWork response', () {
      final overview = BaotaOverview.fromResponses(
        {'system': 'Debian 12', 'version': '11.7.0'},
        networkJson: {
          'cpu': [
            12.5,
            4,
            [15.0, 10.0],
            'Intel',
            2,
            1,
          ],
          'mem': {'memTotal': 3901, 'memRealUsed': 623},
          'load': {'one': 0.15, 'five': 0.08, 'fifteen': 0.02},
          'disk': [
            {
              'path': '/',
              'byte_size': [53687091200, 21474836480, 32212254720],
              'size': ['50G', '20G', '30G', '40%'],
            },
          ],
          'up': 10.5,
          'down': 50.2,
          'upTotal': 1000000,
          'downTotal': 5000000,
          'site_total': 3,
          'database_total': 2,
        },
        fallbackHostname: 'my-server',
      );

      expect(overview.load1, 0.15);
      expect(overview.load5, 0.08);
      expect(overview.load15, 0.02);
      expect(overview.cpuUsagePercent, 12.5);
      expect(overview.cpuCores, 4);
      expect(overview.memoryTotalMb, 3901);
      expect(overview.memoryUsedMb, 623);
      expect(overview.networkUpKb, 10.5);
      expect(overview.networkDownKb, 50.2);
      expect(overview.siteCount, 3);
      expect(overview.databaseCount, 2);
      expect(overview.hostname, 'my-server');
      expect(overview.version, '11.7.0');
      expect(overview.disks.single.totalGb, closeTo(50, 0.01));
      expect(overview.disks.single.usedGb, closeTo(20, 0.01));
      expect(overview.disks.single.usedPercent, 40);
    });

    test('keeps missing values unknown instead of reporting zero', () {
      final overview = BaotaOverview.fromResponses({'system': 'Debian'});

      expect(overview.cpuUsagePercent, isNull);
      expect(overview.cpuCores, isNull);
      expect(overview.memoryTotalMb, isNull);
      expect(overview.memoryUsedMb, isNull);
      expect(overview.memoryUsedPercent, isNull);
      expect(overview.load1, isNull);
      expect(overview.disks, isEmpty);
      expect(overview.primaryDiskUsedPercent, isNull);
      expect(overview.networkUpKb, isNull);
    });

    test('derives used memory from total and free when used is absent', () {
      final overview = BaotaOverview.fromResponses({
        'memTotal': 2048,
        'memFree': 512,
      });

      expect(overview.memoryUsedMb, 1536);
      expect(overview.memoryUsedPercent, 75);
    });

    test('accepts a data envelope for disk information', () {
      final disks = BaotaDisk.listFromJson({
        'data': [
          {'path': '/data', 'size': '200', 'used': 50, 'use': '25'},
        ],
      });

      expect(disks.single.path, '/data');
      expect(disks.single.totalGb, 200);
      expect(disks.single.usedGb, 50);
      expect(disks.single.usedPercent, 25);
    });
  });

  test('parses monitor detail from GetNetWork', () {
    final overview = BaotaOverview.fromResponses(
      {'system': 'Debian 12'},
      networkJson: {
        'cpu_times': {'user': 3.2, 'system': 1.1, 'iowait': 0.2, 'idle': 95.5},
        'mem': {
          'memTotal': 1806,
          'memRealUsed': 646,
          'memBuffers': 85,
          'memCached': 901,
          'memAvailable': 975,
        },
        'load': {
          'one': 0.5,
          'five': 0.4,
          'fifteen': 0.3,
          'max': 4,
          'limit': 4,
          'safe': 3.0,
        },
        'iostat': {
          'ALL': {'read_bytes': 999, 'write_bytes': 999},
          'vda': {
            'read_bytes': 2048,
            'write_bytes': 4096,
            'read_count': 2,
            'write_count': 3,
          },
        },
        'network': {
          'eth0': {
            'up': 6.15,
            'down': 2.72,
            'upTotal': 283420128,
            'downTotal': 1546629703,
            'upPackets': 1370110,
            'downPackets': 2100691,
          },
        },
        'docker_run': 2,
      },
    );

    expect(overview.cpuTimes?.user, 3.2);
    expect(overview.cpuTimes?.iowait, 0.2);
    expect(overview.memoryBuffersMb, 85);
    expect(overview.memoryCachedMb, 901);
    expect(overview.loadLimit, 4);
    expect(overview.loadSafe, 3.0);
    expect(overview.diskIo.single.name, 'vda');
    expect(overview.diskIo.single.readBytes, 2048);
    expect(overview.networkInterfaces.single.name, 'eth0');
    expect(overview.networkInterfaces.single.upKb, 6.15);
    expect(overview.dockerRunning, isTrue);
  });

  group('Baota resource parsing', () {
    test('parses site status and tolerates missing fields', () {
      final sites = BaotaSite.listFromJson({
        'data': [
          {'id': 1, 'name': 'a.com', 'path': '/www/a', 'status': '1'},
          {'id': '2', 'name': 'b.com', 'status': 'stopped'},
          {'id': 3},
          {'id': 4, 'name': 'd.com', 'status': 'mystery'},
        ],
      });

      expect(sites, hasLength(4));
      expect(sites[0].isRunning, isTrue);
      expect(sites[1].isRunning, isFalse);
      expect(sites[2].name, '');
      expect(sites[2].status, '');
      expect(sites[2].isRunning, isNull);
      expect(sites[3].isRunning, isNull);
    });

    test('parses database and cron fields from different versions', () {
      final databases = BaotaDatabase.listFromJson([
        {
          'id': 7,
          'name': 'wp',
          'username': 'wp_user',
          'type': 'MySQL',
          'ps': 'blog',
        },
      ]);
      expect(databases.single.id, '7');
      expect(databases.single.username, 'wp_user');
      expect(databases.single.remark, 'blog');

      final jobs = BaotaCronJob.listFromJson({
        'data': [
          {'id': 1, 'name': 'backup', 'type': 'shell', 'status': 1},
          {
            'id': 2,
            'name': 'report',
            'status': '0',
            'hour': '3',
            'minute': '30',
          },
          {'id': 3, 'name': 'unknown'},
        ],
      });
      expect(jobs[0].isEnabled, isTrue);
      expect(jobs[1].isEnabled, isFalse);
      expect(jobs[1].period, '3:30');
      expect(jobs[1].whereHour, '3');
      expect(jobs[1].whereMinute, '30');
      expect(jobs[2].isEnabled, isNull);

      final backup = BaotaCronJob.fromJson({
        'id': 8,
        'name': 'site backup',
        'type': 'day',
        'where1': '',
        'where_hour': '2',
        'where_minute': '15',
        'sType': 'site',
        'sName': 'xrbk.cn,example.com',
        'sBody': '*.log',
        'save': '5',
        'backupTo': 'localhost',
        'rname': 'nightly',
      });
      expect(backup.type, 'day');
      expect(backup.whereHour, '2');
      expect(backup.whereMinute, '15');
      expect(backup.target, 'xrbk.cn,example.com');
      expect(backup.exclusion, '*.log');
      expect(backup.command, '');
      expect(backup.save, 5);
      expect(backup.note, 'nightly');
    });

    test('parses docker containers and ports', () {
      final containers = BaotaDockerContainer.listFromJson({
        'data': {
          'list': [
            {
              'id': 'abc',
              'name': 'nginx',
              'image': 'nginx:1.27',
              'state': 'running',
              'ports': ['80:80', '443:443'],
            },
          ],
        },
      });

      expect(containers.single.id, 'abc');
      expect(containers.single.isRunning, isTrue);
      expect(containers.single.ports, ['80:80', '443:443']);
    });

    test('reads the documented top-level container_list response', () {
      final containers = BaotaDockerContainer.listFromJson({
        'online_cpus': 2,
        'mem_total': 4090929152,
        'container_list': [
          {
            'container_id': 'ead805da4545',
            'name': 'allinssl',
            'status': 'running',
            'image': 'allinssl/allinssl:latest',
          },
        ],
        'gpu': 0,
      });

      expect(containers.single.id, 'ead805da4545');
      expect(containers.single.name, 'allinssl');
      expect(containers.single.image, 'allinssl/allinssl:latest');
      expect(containers.single.isRunning, isTrue);
    });

    test('parses names from the GetDatabaseList two-dimensional array', () {
      final databases = BaotaDatabase.listFromJson([
        ['information_schema'],
        ['bt_api_test'],
      ]);

      expect(databases.map((item) => item.name), [
        'information_schema',
        'bt_api_test',
      ]);
    });

    test('keeps unknown Docker states tri-state', () {
      final containers = BaotaDockerContainer.listFromJson([
        {'id': '1', 'name': 'missing'},
        {'id': '2', 'name': 'paused', 'state': 'paused'},
        {'id': '3', 'name': 'exited', 'state': 'exited'},
        {'id': '4', 'name': 'status-only', 'status': 'Up 3 minutes'},
        {
          'id': '5',
          'name': 'paused-status',
          'state': 'paused',
          'status': 'Up 5 minutes (Paused)',
        },
        {'id': '6', 'name': 'paused-text', 'status': 'Up 5 minutes (Paused)'},
      ]);

      expect(containers[0].isRunning, isNull);
      expect(containers[1].isRunning, isNull);
      expect(containers[2].isRunning, isFalse);
      expect(containers[3].isRunning, isTrue);
      expect(containers[4].isRunning, isNull);
      expect(containers[5].isRunning, isNull);
    });

    test('recognizes documented state words and keeps unknown values', () {
      const siteStates = {
        '1': true,
        'true': true,
        'running': true,
        'start': true,
        'started': true,
        'on': true,
        'enabled': true,
        '0': false,
        'false': false,
        'stopped': false,
        'stop': false,
        'off': false,
        'disabled': false,
      };
      for (final entry in siteStates.entries) {
        final site = BaotaSite(id: entry.key, name: 'site', status: entry.key);
        expect(site.isRunning, entry.value, reason: 'site status ${entry.key}');
      }
      for (final value in ['', 'RUNNING?', 'partial', 'unknown-state']) {
        expect(
          BaotaSite(id: 's', name: 'site', status: value).isRunning,
          isNull,
          reason: 'site status "$value" must stay unknown',
        );
      }

      const cronStates = {
        'enabled': true,
        'on': true,
        'running': true,
        'disabled': false,
        'off': false,
        'stopped': false,
      };
      for (final entry in cronStates.entries) {
        final job = BaotaCronJob(id: entry.key, name: 'job', status: entry.key);
        expect(job.isEnabled, entry.value, reason: 'cron status ${entry.key}');
      }
      expect(
        const BaotaCronJob(id: 'c', name: 'job', status: 'pending').isEnabled,
        isNull,
      );

      const containerStates = {
        'running': true,
        'exited': false,
        'dead': false,
        'created': false,
        'stopped': false,
        'paused': null,
        'restarting': null,
        'removing': null,
      };
      for (final entry in containerStates.entries) {
        final container = BaotaDockerContainer(
          id: entry.key,
          name: 'c',
          state: entry.key,
        );
        expect(
          container.isRunning,
          entry.value,
          reason: 'container state ${entry.key}',
        );
      }

      const statusOnly = {
        'Up 3 minutes': true,
        'Exited (1) 5 minutes ago': false,
        'Created': false,
        'Dead': false,
        'Up 5 minutes (Paused)': null,
        'Restarting (1) 2 seconds ago': null,
        'Removal In Progress': null,
        'gibberish': null,
      };
      for (final entry in statusOnly.entries) {
        final container = BaotaDockerContainer(
          id: 's',
          name: 'c',
          status: entry.key,
        );
        expect(
          container.isRunning,
          entry.value,
          reason: 'container status "${entry.key}"',
        );
      }
    });
  });
}
