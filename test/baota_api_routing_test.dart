import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_auth.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_cron_api.dart';
import 'package:featherstack/data/api/baota/baota_database_api.dart';
import 'package:featherstack/data/api/baota/baota_docker_api.dart';
import 'package:featherstack/data/api/baota/baota_site_api.dart';

class _Record {
  _Record(this.method, this.path, this.query, this.body);

  final String method;
  final String path;
  final Map<String, String> query;
  final Map<String, String> body;

  @override
  String toString() => '$method $path ${query['action'] ?? ''}';
}

void main() {
  late HttpServer server;
  late BaotaClient client;
  late List<_Record> requests;
  var dockerUnsupported = false;

  setUp(() async {
    requests = [];
    dockerUnsupported = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final bodyText = await utf8.decoder.bind(request).join();
      final body = bodyText.isEmpty
          ? <String, String>{}
          : Uri.splitQueryString(bodyText);
      final record = _Record(
        request.method,
        request.uri.path,
        request.uri.queryParameters,
        body,
      );
      requests.add(record);
      request.response.headers.contentType = ContentType.json;

      final path = request.uri.path;
      if (path.startsWith('/btdocker') && dockerUnsupported) {
        request.response.statusCode = 404;
      } else if (path == '/btdocker/container/get_list' ||
          path == '/mod/docker/com/get_list/stype') {
        request.response.write(
          jsonEncode({
            'online_cpus': 2,
            'mem_total': 4090929152,
            'container_list': [
              {
                'container_id': 'c1',
                'name': 'nginx',
                'status': 'running',
                'image': 'nginx:1.27',
              },
            ],
          }),
        );
      } else if (path == '/data') {
        request.response.write(
          jsonEncode({
            'data': body['table'] == 'databases'
                ? [
                    {'id': 1, 'name': 'db', 'type': 'MySQL'},
                  ]
                : [
                    {'id': 1, 'name': 'example.com', 'status': '1'},
                  ],
          }),
        );
      } else if (path == '/site') {
        request.response.write(jsonEncode({'status': true}));
      } else if (path == '/database') {
        request.response.write(
          jsonEncode([
            ['db'],
          ]),
        );
      } else if (path == '/crontab') {
        request.response.write(
          jsonEncode({
            'data': [
              {'id': 1, 'name': 'backup', 'status': 1},
            ],
          }),
        );
      } else {
        request.response.write(jsonEncode({'status': true}));
      }
      await request.response.close();
    });
    client = BaotaClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'test-api-key',
      userAgent: 'FeatherStack-Test',
    );
    client.clock = () => DateTime.fromMillisecondsSinceEpoch(1700000000123);
  });

  tearDown(() async {
    client.dispose();
    await server.close(force: true);
  });

  test('site API uses the documented /data table route', () async {
    final api = BaotaSiteApi(client);

    final sites = await api.listSites(search: 'example');
    await api.setRunning(sites.single, false);

    final list = requests.first;
    expect(list.method, 'POST');
    expect(list.path, '/data');
    expect(list.query['action'], 'getData');
    expect(list.body['table'], 'sites');
    expect(list.body['p'], '1');
    expect(list.body['limit'], '200');
    expect(list.body['search'], 'example');
    expect(
      list.body['request_token'],
      BaotaAuth.sign('test-api-key', list.body['request_time']!),
    );

    final stop = requests[1];
    expect(stop.method, 'POST');
    expect(stop.path, '/site');
    expect(stop.query['action'], 'SiteStop');
    expect(stop.body['id'], '1');
    expect(stop.body['name'], 'example.com');
  });

  test('database and cron APIs use their documented action routes', () async {
    final databases = await BaotaDatabaseApi(client).listDatabases();
    expect(databases.single.name, 'db');

    final jobs = await BaotaCronApi(client).listCronJobs();
    expect(jobs.single.name, 'backup');
    await BaotaCronApi(client).setEnabled(jobs.single, false);

    expect(
      requests.map((request) => '${request.path}:${request.query['action']}'),
      ['/data:getData', '/crontab:GetCrontab', '/crontab:set_cron_status'],
    );
    expect(requests.every((request) => request.method == 'POST'), isTrue);
  });

  test('docker uses GET /btdocker and sends signed query fields', () async {
    final containers = await BaotaDockerApi(client).listContainers();
    expect(containers.single.name, 'nginx');

    await BaotaDockerApi(client).operate(containers.single, 'restart');

    final list = requests.first;
    expect(list.method, 'GET');
    expect(list.path, '/btdocker/container/get_list');
    expect(list.query['request_time'], '1700000000');
    expect(
      list.query['request_token'],
      BaotaAuth.sign('test-api-key', '1700000000'),
    );

    final restart = requests[1];
    expect(restart.path, '/btdocker/container/restart');
    expect(restart.query['id'], 'c1');
    expect(restart.query['name'], 'nginx');
  });

  test(
    'docker falls back to /mod only when the first route is unsupported',
    () async {
      dockerUnsupported = true;

      final containers = await BaotaDockerApi(client).listContainers();

      expect(containers.single.name, 'nginx');
      expect(requests.map((request) => request.path), [
        '/btdocker/container/get_list',
        '/mod/docker/com/get_list/stype',
      ]);
    },
  );

  test('no Baota request is sent to a 1Panel /api/v2 route', () async {
    final api = BaotaSiteApi(client);
    await api.listSites();
    await BaotaDatabaseApi(client).listDatabases();
    await BaotaCronApi(client).listCronJobs();

    expect(
      requests.where((request) => request.path.startsWith('/api/v2')),
      isEmpty,
    );
    expect(
      requests.every(
        (request) =>
            request.path == '/data' ||
            request.path == '/site' ||
            request.path == '/database' ||
            request.path == '/crontab' ||
            request.path.startsWith('/btdocker') ||
            request.path.startsWith('/mod/docker'),
      ),
      isTrue,
    );
  });
}
