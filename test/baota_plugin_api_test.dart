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
                  'status': true,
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
                  // 面板把未安装/未运行状态写成 status:false，不能误判为接口失败。
                  'status': false,
                  'versions': [
                    {'m_version': '2.1', 'version': '2.1'},
                  ],
                }),
              );
            case 'broken':
              request.response.write(
                jsonEncode({
                  'status': false,
                  'msg': '绑定失效，请重新绑定账号.',
                }),
              );
            case 'mysql':
              request.response.write(
                jsonEncode({
                  'name': 'mysql',
                  'title': 'MySQL',
                  'setup': false,
                  'status': false,
                  // 旧版本在前：面板默认安装的版本不一定是第一个。
                  'versions': [
                    {
                      'm_version': '5.7',
                      'version': '5.7',
                      'name': 'MySQL 5.7.44',
                    },
                    {
                      'm_version': '8.0',
                      'version': '8.0',
                      'name': 'MySQL 8.0.40',
                    },
                  ],
                }),
              );
            case 'mysql-mixed':
              // 真实面板会把同一插件下的兄弟软件一起列出。
              request.response.write(
                jsonEncode({
                  'name': 'mysql-mixed',
                  'title': 'MySQL',
                  'setup': false,
                  'status': false,
                  'versions': [
                    {'m_version': '5.6', 'version': '5.6'},
                    {'m_version': '8.0', 'version': '8.0'},
                    {'m_version': '9.0', 'version': '9.0'},
                    {'m_version': '9.7', 'version': '9.7'},
                    {'m_version': 'AliSQL', 'version': 'AliSQL'},
                    {'m_version': 'greatsql_5.7', 'version': 'greatsql_5.7'},
                    {'m_version': 'mariadb_10.11', 'version': 'mariadb_10.11'},
                    {'m_version': 'mariadb_12.3', 'version': 'mariadb_12.3'},
                  ],
                }),
              );
            default:
              request.response.write(jsonEncode(false));
          }
        default:
          request.response.write(
            jsonEncode({
              'status': true,
              'msg': 'OK',
            }),
          );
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
    expect(syssafe.running, isFalse);
    expect(syssafe.availableVersion, '2.1');
    expect(syssafe.canInstall, isTrue);

    expect(await api.find('missing'), isNull);
    await expectLater(
      api.find('broken'),
      throwsA(
        isA<BaotaPluginException>().having(
          (error) => error.message,
          'message',
          contains('绑定失效'),
        ),
      ),
    );
    expect(requests.map((r) => r.action), [
      'get_soft_find',
      'get_soft_find',
      'get_soft_find',
      'get_soft_find',
    ]);
  });

  test('lists every installable version the panel reports', () async {
    final api = BaotaPluginApi(client);

    final info = await api.find('mysql');

    expect(info, isNotNull);
    expect(info!.selectableVersions.map((item) => item.version), [
      '5.7',
      '8.0',
    ]);
    expect(info.selectableVersions.first.label, 'MySQL 5.7.44');
    expect(info.canInstall, isTrue);
  });

  test('keeps sibling database builds out of the MySQL version picker', () async {
    final api = BaotaPluginApi(client);

    final info = await api.find('mysql-mixed');

    expect(info, isNotNull);
    // 面板的 `versions` 里混着 AliSQL / GreatSQL / MariaDB，安装 MySQL 时
    // 只应看到 MySQL 自己的版本。
    expect(info!.versions, hasLength(8));
    expect(info.selectableVersions.map((item) => item.version), [
      '5.6',
      '8.0',
      '9.0',
      '9.7',
    ]);
  });

  test('uninstalls a plugin by internal name', () async {
    final api = BaotaPluginApi(client);

    await api.uninstall('syssafe');

    expect(requests.map((r) => r.action), ['uninstall_plugin']);
    expect(requests.single.body['sName'], 'syssafe');
  });
}
