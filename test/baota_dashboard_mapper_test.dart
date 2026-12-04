import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/baota/baota_dashboard_mapper.dart';

Map<String, dynamic> _fixture() {
  return {
    'title': '贵州华为服务器',
    'system': 'Debian GNU/Linux 12 (bookworm) x86_64(Py3.13.14)',
    'simple_system': 'Debian 12',
    'version': '13.2.0',
    'time': '4天',
    'site_total': 3,
    'database_total': 2,
    'cpu': [
      12.5,
      2,
      [10.0, 15.0],
      'Intel Xeon',
      2,
      4,
    ],
    'cpu_times': {'总进程数': 115, '活动进程数': 1},
    'mem': {
      'memTotal': 1806,
      'memFree': 408,
      'memBuffers': 99,
      'memCached': 813,
      'memAvailable': 1133,
      'memRealUsed': 486,
    },
    'load': {'one': 0.5, 'five': 0.25, 'fifteen': 0.1},
    'network': {'upTotal': 154743947, 'downTotal': 1041293873},
    'upTotal': 154743947,
    'downTotal': 1041293873,
    'iostat': {
      'ALL': {
        'read_count': 11,
        'write_count': 22,
        'read_bytes': 1024,
        'write_bytes': 2048,
        'read_time': 3,
        'write_time': 4,
      },
    },
    'disk': [
      {
        'path': '/',
        'filesystem': '/dev/vda1',
        'type': 'ext4',
        'byte_size': [42157305856, 5751062528, 34564284416],
        'size': ['39.3 GB', '5.4 GB', '32.2 GB', '14.27%', '1.7 GB', '5.4'],
        'inodes': [2621440, 102130, 2519310, '3.90 %'],
      },
    ],
  };
}

void main() {
  group('BaotaDashboardMapper', () {
    test('maps system info into the unified dashboard', () {
      final dashboard = BaotaDashboardMapper.parse(
        _fixture(),
        host: '203.0.113.10',
        cronjobCount: 1,
        appCount: 6,
      );
      final base = dashboard.base;
      final current = dashboard.current;

      expect(base.hostname, '贵州华为服务器');
      expect(base.ipV4Addr, '203.0.113.10');
      expect(base.platformFamily, 'debian');
      expect(base.platformVersion, '12');
      expect(base.prettyDistro, 'Debian 12');
      expect(base.kernelArch, 'x86_64');
      expect(base.cpuLogicalCores, 2);
      expect(base.cpuCores, 2);
      expect(base.cpuModelName, 'Intel Xeon');
      expect(base.websiteNumber, 3);
      expect(base.databaseNumber, 2);
      expect(base.cronjobNumber, 1);
      expect(base.appInstalledNumber, 6);

      expect(current.cpuUsedPercent, 12.5);
      expect(current.cpuUsed, closeTo(0.25, 0.0001));
      expect(current.cpuPercent, [10.0, 15.0]);
      expect(current.uptimeSeconds, 4 * 86400);
      expect(current.procs, 115);
      expect(current.memoryTotal, 1806 * 1024 * 1024);
      expect(current.memoryUsed, 486 * 1024 * 1024);
      expect(current.memoryUsedPercent, closeTo(26.91, 0.02));
      expect(current.load1, 0.5);
      expect(current.loadUsagePercent, 25);
      expect(current.netBytesSent, 154743947);
      expect(current.netBytesRecv, 1041293873);
      expect(current.ioReadBytes, 1024);
      expect(current.ioWriteBytes, 2048);
      expect(current.disks, hasLength(1));
      expect(current.disks.first.path, '/');
      expect(current.disks.first.total, 42157305856);
      expect(current.disks.first.used, 5751062528);
      expect(current.disks.first.usedPercent, closeTo(14.27, 0.01));
      expect(current.disks.first.inodesTotal, 2621440);
      expect(current.disks.first.inodesUsedPercent, closeTo(3.90, 0.01));
    });

    test('missing fields do not throw or fabricate values', () {
      final dashboard = BaotaDashboardMapper.parse({}, host: '10.0.0.1');

      expect(dashboard.base.hostname, '');
      expect(dashboard.base.cpuLogicalCores, 0);
      expect(dashboard.current.memoryTotal, 0);
      expect(dashboard.current.memoryUsedPercent, 0);
      expect(dashboard.current.disks, isEmpty);
      expect(dashboard.current.uptimeSeconds, 0);
    });

    test('parses compound uptime strings', () {
      final dashboard = BaotaDashboardMapper.parse({
        'time': '1天2小时30分钟',
      }, host: 'h');
      expect(dashboard.current.uptimeSeconds, 86400 + 2 * 3600 + 30 * 60);
    });

    test('accepts load returned as a list by older panels', () {
      final dashboard = BaotaDashboardMapper.parse({
        'load': [0.4, 0.3, 0.2],
        'cpu': [50, 4],
        'mem': {'memTotal': 2048, 'memRealUsed': 512},
      }, host: 'h');

      expect(dashboard.current.load1, 0.4);
      expect(dashboard.current.load5, 0.3);
      expect(dashboard.current.load15, 0.2);
      expect(dashboard.current.memoryUsed, 512 * 1024 * 1024);
    });
  });
}
