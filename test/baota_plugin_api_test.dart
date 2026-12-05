import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_plugin_api.dart';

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
      final record = _Record(request.uri.queryParameters, body);
      requests.add(record);
      request.response.headers.contentType = ContentType.json;
      switch (record.action) {
        case 'get_soft_find':
          switch (record.body['sName']) {
            case 'btwaf':
              request.response.write(
                jsonEncode({
                  'name': 'btwaf',
                  'title': 'Nginx 防火墙',
                  'ps': 'Web 应用防火墙',
                  'setup': true,
                  'version': '9.6',
                  'versions': [
                    {'m_version': '9.6', 'version': '9.6'},
                  ],
                }),
              );
            case 'syssafe':
              request.response.write(
                jsonEncode({
                  'name': 'syssafe',
                  'title': '系统加固',
                  'setup': false,
                  'versions': [
                    {'m_version': '2.1', 'version': '2.1'},
                  ],
                }),
              );
            default:
              request.response.write(jsonEncode(false));
          }
        default:
          request.response.write(jsonEncode({'status': true}));
      }
      await request.response.close();
    });
    client = BaotaClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'plugin-test-key',
      userAgent: 'FeatherStack-Test',
    );
    client.clock = () => DateTime.fromMillisecondsSinceEpoch(1700000000123);
  });

  tearDown(() async {
    client.dispose();
    await server.close(force: true);
  });

  test('reads installed and available plugin state', () async {
    final api = BaotaPluginApi(client);

    final waf = await api.find('btwaf');
    expect(waf, isNotNull);
    expect(waf!.installed, isTrue);
    expect(waf.title, 'Nginx 防火墙');
    expect(waf.installedVersion, '9.6');
    expect(waf.canInstall, isFalse);

    final syssafe = await api.find('syssafe');
    expect(syssafe, isNotNull);
    expect(syssafe!.installed, isFalse);
    expect(syssafe.availableVersion, '2.1');
    expect(syssafe.canInstall, isTrue);

    expect(await api.find('missing'), isNull);
    expect(requests.map((r) => r.action), [
      'get_soft_find',
      'get_soft_find',
      'get_soft_find',
    ]);
  });

  test('installs a missing plugin with its version fields', () async {
    final api = BaotaPluginApi(client);

    await api.install('syssafe');

    expect(requests.map((r) => r.action), ['get_soft_find', 'install_plugin']);
    expect(requests[1].body['sName'], 'syssafe');
    expect(requests[1].body['version'], '2.1');
    expect(requests[1].body['min_version'], '2.1');
  });

  test('does not reinstall an installed plugin', () async {
    final api = BaotaPluginApi(client);

    await api.install('btwaf');

    expect(requests.map((r) => r.action), ['get_soft_find']);
  });
}
