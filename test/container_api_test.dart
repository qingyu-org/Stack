import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/dio_client.dart';
import 'package:featherstack/data/api/container_api.dart';

void main() {
  late HttpServer server;
  late DioClient client;
  late ContainerApi api;
  late List<Map<String, dynamic>> bodies;
  late List<String> paths;

  setUp(() async {
    bodies = [];
    paths = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      paths.add(request.uri.path);
      final text = await utf8.decoder.bind(request).join();
      bodies.add(text.isEmpty ? {} : jsonDecode(text) as Map<String, dynamic>);
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'code': 200,
          'data': request.uri.path.endsWith('/byimage')
              ? [
                  {'name': 'web', 'state': 'running'},
                ]
              : null,
        }),
      );
      await request.response.close();
    });
    client = DioClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'test-key',
      userAgent: 'FeatherStack-Test',
    );
    api = ContainerApi(client);
  });

  tearDown(() async {
    client.dispose();
    await server.close(force: true);
  });

  test('upgrade payload defaults to a normal update', () async {
    await api.upgradeContainer(
      taskID: 'task-1',
      names: ['web'],
      image: 'nginx:latest',
      forcePull: false,
    );

    expect(paths, ['/api/v2/containers/upgrade']);
    expect(bodies.single['taskID'], 'task-1');
    expect(bodies.single['names'], ['web']);
    expect(bodies.single['image'], 'nginx:latest');
    expect(bodies.single['forcePull'], isFalse);
  });

  test('force pull is sent only when explicitly enabled', () async {
    await api.upgradeContainer(
      taskID: 'task-2',
      names: ['web', 'worker'],
      image: 'ghcr.io/example/app:2.1',
      forcePull: true,
    );

    expect(bodies.single['forcePull'], isTrue);
    expect(bodies.single['names'], ['web', 'worker']);
    expect(bodies.single['image'], 'ghcr.io/example/app:2.1');
  });

  test('image preview uses the by-image endpoint', () async {
    final containers = await api.getContainersByImage('nginx:latest');

    expect(paths, ['/api/v2/containers/list/byimage']);
    expect(bodies.single['name'], 'nginx:latest');
    expect(containers.single.name, 'web');
    expect(containers.single.state, 'running');
  });
}
