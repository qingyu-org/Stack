import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_auth.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/repositories_impl/baota_repository_impl.dart';
import 'package:featherstack/domain/repositories/baota_repository.dart';

/// Full-stack Baota check: a real HTTP server enforcing the official
/// `request_time` / `request_token` signature, driven through the same
/// repository the UI uses. State changes are observed on subsequent reads.
class _BaotaPanel {
  _BaotaPanel(this.server, this.apiKey);

  final HttpServer server;
  final String apiKey;
  final List<String> calls = [];
  final Map<String, String> siteStatus = {'1': '1', '2': '0'};
  final Map<String, String> cronStatus = {'11': '1'};
  final Map<String, String> containerState = {'c1': 'running'};

  static Future<_BaotaPanel> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final panel = _BaotaPanel(server, 'e2e-api-key');
    panel._listen();
    return panel;
  }

  String get baseUrl => 'http://127.0.0.1:${server.port}';

  BaotaRepository get repository => BaotaRepositoryImpl(
    BaotaClient(
      baseUrl: baseUrl,
      apiKey: apiKey,
      userAgent: 'FeatherStack-E2E',
      requestTimeout: const Duration(seconds: 2),
    ),
  );

  Future<void> _listen() async {
    await for (final request in server) {
      final text = await utf8.decoder.bind(request).join();
      final body = text.isEmpty
          ? <String, String>{}
          : Uri.splitQueryString(text);
      final action = request.uri.queryParameters['action'] ?? '';
      calls.add('${request.method} ${request.uri.path}:$action');

      final time =
          body['request_time'] ?? request.uri.queryParameters['request_time'];
      final token =
          body['request_token'] ?? request.uri.queryParameters['request_token'];
      if (time == null || token != BaotaAuth.sign(apiKey, time)) {
        request.response.statusCode = 401;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({'status': false, 'msg': 'request_token 无效'}),
        );
        await request.response.close();
        continue;
      }

      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(_answer(request, body, action)));
      await request.response.close();
    }
  }

  Object? _answer(
    HttpRequest request,
    Map<String, String> body,
    String action,
  ) {
    final path = request.uri.path;
    if (path == '/system') {
      switch (action) {
        case 'GetSystemTotal':
          return {
            'system': 'Ubuntu 24.04',
            'hostname': 'e2e-host',
            'cpuRealUsed': 7.5,
            'cpuNum': 4,
            'memTotal': 4096,
            'memRealUsed': 1024,
            'time': '6 days',
            'load': [0.1, 0.2, 0.3],
          };
        case 'GetDiskInfo':
          return [
            {
              'path': '/',
              'size': ['100', '0'],
              'used': ['40', '0'],
              'avail': ['60', '0'],
              'use': '40',
            },
          ];
        case 'GetNetWork':
          return {
            'cpu': [
              7.5,
              4,
              [8.0, 7.0],
              'vCPU',
              2,
              1,
            ],
            'mem': {'memTotal': 4096, 'memRealUsed': 1024},
            'load': {'one': 0.1, 'five': 0.2, 'fifteen': 0.3},
            'disk': [
              {
                'path': '/',
                'byte_size': [107374182400, 42949672960, 64424509440],
                'size': ['100G', '40G', '60G', '40%'],
              },
            ],
            'up': 2048,
            'down': 4096,
            'upTotal': 1048576,
            'downTotal': 2097152,
            'site_total': 2,
            'database_total': 1,
            'time': '6 days',
            'system': 'Ubuntu 24.04',
          };
      }
      return {'status': false, 'msg': '接口不存在'};
    }
    if (path == '/data') {
      if (body['table'] == 'sites') {
        return {
          'data': [
            for (final entry in siteStatus.entries)
              {
                'id': entry.key,
                'name': 'site-${entry.key}',
                'status': entry.value,
              },
          ],
        };
      }
      if (body['table'] == 'databases') {
        return {
          'data': [
            {
              'id': 21,
              'name': 'e2e_db',
              'username': 'e2e_user',
              'type': 'MySQL',
            },
          ],
        };
      }
      return {'data': const []};
    }
    if (path == '/site') {
      siteStatus[body['id'] ?? ''] = action == 'SiteStart' ? '1' : '0';
      return {'status': true};
    }
    if (path == '/database') {
      return [
        ['e2e_db'],
      ];
    }
    if (path == '/crontab') {
      if (action == 'GetCrontab') {
        return {
          'data': [
            for (final entry in cronStatus.entries)
              {
                'id': entry.key,
                'name': 'job-${entry.key}',
                'type': 'shell',
                'status': entry.value,
                'hour': '3',
                'minute': '30',
              },
          ],
        };
      }
      cronStatus[body['id'] ?? ''] = action == 'set_cron_status'
          ? (body['status'] ?? '0')
          : (action == 'StartCron' ? '1' : '0');
      return {'status': true};
    }
    if (path.startsWith('/btdocker/container')) {
      if (path.endsWith('/get_list')) {
        return {
          'online_cpus': 2,
          'mem_total': 4090929152,
          'container_list': [
            for (final entry in containerState.entries)
              {
                'container_id': entry.key,
                'name': 'container-${entry.key}',
                'image': 'nginx:1.27',
                'status': entry.value,
                'ports': ['8080:80'],
              },
          ],
          'gpu': 0,
        };
      }
      final operation = path.split('/').last;
      containerState[request.uri.queryParameters['id'] ?? ''] =
          operation == 'start' ? 'running' : 'stopped';
      return {'status': true};
    }
    return {'status': false, 'msg': '接口不存在'};
  }

  Future<void> close() => server.close(force: true);
}

void main() {
  test('Baota repository drives a signed panel end to end', () async {
    final panel = await _BaotaPanel.start();
    final repository = panel.repository;
    try {
      final overview = await repository.getOverview();
      expect(overview.system, 'Ubuntu 24.04');
      expect(overview.hostname, 'e2e-host');
      expect(overview.cpuUsagePercent, 7.5);
      expect(overview.memoryUsedPercent, 25);
      expect(overview.disks.single.usedPercent, 40);
      expect(overview.networkUpKb, 2048);
      expect(overview.load1, 0.1);
      expect(overview.siteCount, 2);

      final sites = await repository.listSites();
      expect(sites.map((site) => site.name), ['site-1', 'site-2']);
      expect(sites.first.isRunning, isTrue);
      expect(sites.last.isRunning, isFalse);

      await repository.setSiteRunning(sites.first, false);
      final afterStop = await repository.listSites();
      expect(afterStop.first.isRunning, isFalse);
      await repository.setSiteRunning(afterStop.first, true);
      expect((await repository.listSites()).first.isRunning, isTrue);

      final databases = await repository.listDatabases();
      expect(databases.single.name, 'e2e_db');
      expect(databases.single.username, 'e2e_user');

      final jobs = await repository.listCronJobs();
      expect(jobs.single.isEnabled, isTrue);
      expect(jobs.single.period, '3:30');
      await repository.setCronEnabled(jobs.single, false);
      expect((await repository.listCronJobs()).single.isEnabled, isFalse);

      final containers = await repository.listDockerContainers();
      expect(containers.single.name, 'container-c1');
      expect(containers.single.isRunning, isTrue);
      await repository.operateDockerContainer(containers.single, 'stop');
      final stopped = await repository.listDockerContainers();
      expect(stopped.single.state, 'stopped');
      await repository.operateDockerContainer(stopped.single, 'start');
      expect(
        (await repository.listDockerContainers()).single.isRunning,
        isTrue,
      );

      expect(
        panel.calls,
        containsAll([
          'POST /system:GetSystemTotal',
          'POST /system:GetNetWork',
          'POST /data:getData',
          'POST /site:SiteStop',
          'POST /site:SiteStart',
          'POST /crontab:GetCrontab',
          'POST /crontab:set_cron_status',
          'GET /btdocker/container/get_list:',
          'GET /btdocker/container/stop:',
          'GET /btdocker/container/start:',
        ]),
      );
    } finally {
      await panel.close();
    }
  });
}
