import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_file_api.dart';
import 'package:featherstack/presentation/common/file/panel_file_source.dart';

class _Record {
  _Record(this.query, this.body);

  final Map<String, String> query;
  final Map<String, String> body;

  String get action => query['action'] ?? '';
}

void main() {
  late HttpServer server;
  late BaotaClient client;
  late List<_Record> requests;

  setUp(() async {
    requests = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final bodyText = await utf8.decoder.bind(request).join();
      final body = bodyText.isEmpty
          ? <String, String>{}
          : Uri.splitQueryString(bodyText);
      requests.add(_Record(request.uri.queryParameters, body));
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'status': true}));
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

  test('copy, compress, extract and permissions use panel fields', () async {
    final api = BaotaFileApi(client);

    await api.copy('/www/a.txt', '/www/a.copy.txt');
    await api.compress(
      dirPath: '/www',
      names: ['a.txt', 'b.txt'],
      archivePath: '/www/backup.zip',
    );
    await api.extract(archivePath: '/www/backup.zip', targetDir: '/www/out');
    await api.setPermissions(path: '/www/a.txt', mode: '755', owner: 'www');

    expect(requests[0].action, 'CopyFile');
    expect(requests[0].body['sfile'], '/www/a.txt');
    expect(requests[0].body['dfile'], '/www/a.copy.txt');

    expect(requests[1].action, 'Zip');
    expect(requests[1].body['path'], '/www');
    expect(requests[1].body['sfile'], 'a.txt,b.txt');
    expect(requests[1].body['dfile'], '/www/backup.zip');
    expect(requests[1].body['z_type'], 'zip');

    expect(requests[2].action, 'UnZip');
    expect(requests[2].body['sfile'], '/www/backup.zip');
    expect(requests[2].body['dfile'], '/www/out');

    expect(requests[3].action, 'SetFileAccess');
    expect(requests[3].body['filename'], '/www/a.txt');
    expect(requests[3].body['access'], '755');
    expect(requests[3].body['user'], 'www');
  });

  test('baota file source requires absolute target paths', () {
    final source = BaotaPanelFileSource(() async => throw UnimplementedError());

    expect(source.supportsFileCopy, isTrue);
    expect(source.supportsArchive, isTrue);
    expect(source.supportsPermissions, isTrue);
    expect(source.requiresAbsolutePaths, isTrue);
  });

  test('target path validation rejects traversal and duplicate separators', () {
    expect(isValidPanelTargetPath('/www/a', absolute: true), isTrue);
    expect(isValidPanelTargetPath('/www/a/b/', absolute: true), isTrue);
    expect(isValidPanelTargetPath('/', absolute: true), isTrue);
    expect(isValidPanelTargetPath('www/a', absolute: true), isFalse);
    expect(isValidPanelTargetPath('//www/a', absolute: true), isFalse);
    expect(isValidPanelTargetPath('/www//a', absolute: true), isFalse);
    expect(isValidPanelTargetPath('/www/../a', absolute: true), isFalse);
    expect(isValidPanelTargetPath('/www/..\\a', absolute: true), isFalse);
    expect(isValidPanelTargetPath('', absolute: true), isFalse);
    expect(isValidPanelTargetPath('foo/bar', absolute: false), isTrue);
    expect(isValidPanelTargetPath('foo/../bar', absolute: false), isFalse);
  });
}
