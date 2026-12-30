import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/dio_client.dart';
import 'package:featherstack/data/api/database_api.dart';

void main() {
  late HttpServer server;
  late DioClient client;
  late DatabaseApi api;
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
          'data': request.uri.path.endsWith('/del/check')
              ? [
                  {'type': 'website', 'name': 'example.com'},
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
    api = DatabaseApi(client);
  });

  tearDown(() async {
    client.dispose();
    await server.close(force: true);
  });

  test('isPostgresType detects PostgreSQL variants only', () {
    for (final type in ['postgresql', 'postgresql-cluster', 'pgvector']) {
      expect(DatabaseApi.isPostgresType(type), isTrue, reason: type);
    }
    for (final type in ['mysql', 'mariadb', 'mysql-cluster', 'redis']) {
      expect(DatabaseApi.isPostgresType(type), isFalse, reason: type);
    }
  });

  test('mysql checkDelete uses the MySQL endpoint', () async {
    final resources = await api.checkDelete(
      id: 3,
      type: 'mysql',
      database: 'mysql-main',
    );

    expect(paths, ['/api/v2/databases/del/check']);
    expect(bodies.single, {'id': 3, 'type': 'mysql', 'database': 'mysql-main'});
    expect(resources.single.type, 'website');
    expect(resources.single.name, 'example.com');
  });

  test('postgresql checkDelete uses the PostgreSQL endpoint', () async {
    for (final type in ['postgresql', 'postgresql-cluster', 'pgvector']) {
      paths.clear();
      bodies.clear();
      await api.checkDelete(id: 7, type: type, database: 'pg-main');

      expect(paths, ['/api/v2/databases/pg/del/check'], reason: type);
      expect(bodies.single['type'], type);
    }
  });

  test('mysql deleteDatabase uses the MySQL endpoint', () async {
    await api.deleteDatabase(
      id: 5,
      type: 'mariadb',
      database: 'maria-main',
      forceDelete: true,
      deleteBackup: true,
    );

    expect(paths, ['/api/v2/databases/del']);
    expect(bodies.single, {
      'id': 5,
      'type': 'mariadb',
      'database': 'maria-main',
      'forceDelete': true,
      'deleteBackup': true,
    });
  });

  test('postgresql deleteDatabase uses the PostgreSQL endpoint', () async {
    await api.deleteDatabase(
      id: 7,
      type: 'postgresql-cluster',
      database: 'pg-main',
      forceDelete: false,
      deleteBackup: true,
    );

    expect(paths, ['/api/v2/databases/pg/del']);
    expect(bodies.single, {
      'id': 7,
      'type': 'postgresql-cluster',
      'database': 'pg-main',
      'forceDelete': false,
      'deleteBackup': true,
    });
  });

  test('mysql changePassword uses the generic endpoint', () async {
    await api.changePassword(
      id: 1,
      from: 'local',
      type: 'mysql',
      database: 'mysql-main',
      value: 'cGFzcw==',
    );

    expect(paths, ['/api/v2/databases/change/password']);
    expect(bodies.single['value'], 'cGFzcw==');
  });

  test('postgresql changePassword uses the PostgreSQL endpoint', () async {
    await api.changePassword(
      id: 2,
      from: 'local',
      type: 'postgresql',
      database: 'pg-main',
      value: 'cGFzcw==',
    );

    expect(paths, ['/api/v2/databases/pg/password']);
    expect(bodies.single, {
      'id': 2,
      'from': 'local',
      'type': 'postgresql',
      'database': 'pg-main',
      'value': 'cGFzcw==',
    });
  });
}
