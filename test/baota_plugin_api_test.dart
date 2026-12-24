import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_database_api.dart';
import 'package:featherstack/data/api/baota/baota_plugin_api.dart';
import 'package:featherstack/data/dto/baota/baota_plugin_dto.dart';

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
                jsonEncode({'status': false, 'msg': '绑定失效，请重新绑定账号.'}),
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
            case 'mysql-fail':
              request.response.write(
                jsonEncode({
                  'name': 'mysql',
                  'title': 'MySQL',
                  'setup': false,
                  'status': false,
                  'versions': [
                    {'m_version': '5.7', 'version': '5.7'},
                  ],
                }),
              );
            case 'mysql-changed':
              // 用户确认 8.0 后面板目录变化，只在列表里留下 5.7。
              request.response.write(
                jsonEncode({
                  'name': 'mysql',
                  'title': 'MySQL',
                  'setup': false,
                  'status': false,
                  'versions': [
                    {'m_version': '5.7', 'version': '5.7'},
                  ],
                }),
              );
            case 'supervisor':
              request.response.write(
                jsonEncode({
                  'name': 'supervisor',
                  'title': 'Supervisor管理器',
                  'setup': false,
                  'status': false,
                  'versions': [
                    {'m_version': '3', 'version': '0.6'},
                  ],
                }),
              );
            case 'total':
              // 真实面板：网站监控的安装包只兼容更新的面板版本。
              request.response.write(
                jsonEncode({
                  'name': 'total',
                  'title': '网站监控报表',
                  'setup': false,
                  'status': false,
                  'panel_version': '9.9.3',
                  'versions': [
                    {'m_version': '7', 'version': '7', 'm_compatible': '9.9.5'},
                  ],
                }),
              );
            case 'total-ok':
              request.response.write(
                jsonEncode({
                  'name': 'total-ok',
                  'title': '网站监控报表',
                  'setup': false,
                  'status': false,
                  'panel_version': '9.9.3',
                  'versions': [
                    {'m_version': '7', 'version': '7', 'm_compatible': '9.6'},
                  ],
                }),
              );
            default:
              request.response.write(jsonEncode(false));
          }
        case 'install_plugin':
          if (record.body['sName'] == 'supervisor') {
            request.response.write(
              jsonEncode({
                'name': 'supervisor',
                'tmp_path': '/www/server/panel/temp/supervisor',
                'install_opt': 'i',
                'versions': [
                  {'m_version': '3', 'version': '0.6'},
                ],
              }),
            );
          } else {
            request.response.write(
              jsonEncode({
                'status': true,
                'msg_id': 'msg-1',
                'msg': record.body['sName'] == 'mysql-fail'
                    ? '安装失败：磁盘空间不足'
                    : 'Installation task added to queue',
              }),
            );
          }
        case 'input_package':
          if (record.body['plugin_name'] == 'bad') {
            request.response.write(
              jsonEncode({
                'status': false,
                'msg': '安装失败: <pre>line1\nline2</pre>',
              }),
            );
          } else {
            request.response.write(
              jsonEncode({'status': true, 'msg': '安装成功!'}),
            );
          }
        case 'get_download_speed':
          if (record.body['plugin_name'] == 'supervisor') {
            request.response.write(
              jsonEncode({
                'status': true,
                'down_size': 524288,
                'total_size': 1048576,
                'down_pre': 50.0,
                'sec_speed': 102400,
                'need_time': 5,
              }),
            );
          } else {
            request.response.write(
              jsonEncode({'status': false, 'msg': '指定进度信息不存在!'}),
            );
          }
        default:
          request.response.write(
            jsonEncode({
              'status': true,
              'msg': record.action == 'install_plugin'
                  ? (record.body['sName'] == 'mysql-fail'
                        ? '安装失败：磁盘空间不足'
                        : 'Installation task added to queue')
                  : 'OK',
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

  test('installs a missing plugin with its version fields', () async {
    final api = BaotaPluginApi(client);

    final result = await api.install('syssafe');

    expect(requests.map((r) => r.action), ['get_soft_find', 'install_plugin']);
    expect(requests[1].body['sName'], 'syssafe');
    expect(requests[1].body['version'], '2.1');
    expect(requests[1].body['min_version'], '2.1');
    expect(requests[1].body['type'], '1');
    expect(result.message, 'Installation task added to queue');
    expect(result.version, '2.1');
    expect(result.started, isTrue);
    expect(result.outcome, BaotaPluginInstallOutcome.queued);
  });

  test('lists every installable version the panel reports', () async {
    final api = BaotaPluginApi(client);

    final info = await api.find('mysql');

    expect(info, isNotNull);
    expect(info!.selectableVersions.map((item) => item.version), [
      '5.7',
      '8.0',
    ]);
    // 展示名和版本号不同时，标签带上版本号，避免只看到名字分不清选的是哪个。
    expect(info.selectableVersions.first.label, '5.7 · MySQL 5.7.44');
    expect(info.canInstall, isTrue);
  });

  test(
    'keeps duplicate display versions distinguishable and parses scalars',
    () {
      final info = BaotaPluginInfo.fromJson('syssafe', {
        'name': 'syssafe',
        'setup': false,
        'versions': [
          {'m_version': '6', 'version': '0.6'},
          {'m_version': '6', 'version': '0.7'},
          {'m_version': '6', 'version': '0.7'},
          7,
        ],
      });

      expect(info.selectableVersions.map((item) => item.label), [
        '6 (min 0.6)',
        '6 (min 0.7)',
        '7',
      ]);
    },
  );

  test(
    'keeps sibling database builds out of the MySQL version picker',
    () async {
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

      await api.install('mysql-mixed', version: '9.0', minVersion: '9.0');
      expect(requests.last.body['version'], '9.0');
      expect(requests.last.body['min_version'], '9.0');
    },
  );

  test('installs the selected version with its paired min_version', () async {
    final api = BaotaPluginApi(client);

    final result = await api.install(
      'mysql',
      version: '8.0',
      minVersion: '8.0',
    );

    expect(requests.map((r) => r.action), ['get_soft_find', 'install_plugin']);
    expect(requests[1].body['version'], '8.0');
    expect(requests[1].body['min_version'], '8.0');
    expect(result.version, '8.0');
  });

  test('installs MySQL through the database api', () async {
    final api = BaotaDatabaseApi(client);

    final result = await api.installMysql(version: '8.0', minVersion: '8.0');

    expect(requests.map((r) => r.action), ['get_soft_find', 'install_plugin']);
    expect(requests.last.body['sName'], 'mysql');
    expect(requests.last.body['version'], '8.0');
    expect(requests.last.body['min_version'], '8.0');
    expect(requests.last.body['type'], '1');
    expect(result.started, isTrue);
  });

  test('a selected version overrides the panel default', () async {
    final api = BaotaPluginApi(client);

    await api.install('mysql', version: '8.0');

    // 只给版本号时仍要从 versions 里找出配对的 min_version。
    expect(requests[1].body['version'], '8.0');
    expect(requests[1].body['min_version'], '8.0');
  });

  test(
    'does not silently switch when the selected version disappears',
    () async {
      final api = BaotaPluginApi(client);

      await expectLater(
        api.install('mysql-changed', version: '8.0', minVersion: '8.0'),
        throwsA(
          isA<BaotaPluginException>().having(
            (error) => error.message,
            'message',
            contains('8.0'),
          ),
        ),
      );
      expect(
        requests.where((request) => request.action == 'install_plugin'),
        isEmpty,
      );
    },
  );

  test('refuses a min_version-only install instead of guessing', () async {
    final api = BaotaPluginApi(client);

    await expectLater(
      api.install('mysql', minVersion: '8.0'),
      throwsA(isA<BaotaPluginException>()),
    );
    expect(
      requests.where((request) => request.action == 'install_plugin'),
      isEmpty,
    );
  });

  test('does not reinstall an installed plugin', () async {
    final api = BaotaPluginApi(client);

    await api.install('btwaf');

    expect(requests.map((r) => r.action), ['get_soft_find']);
  });

  test('blocks install when no version matches the panel version', () async {
    final api = BaotaPluginApi(client);

    final info = await api.find('total');
    expect(info, isNotNull);
    expect(info!.panelVersion, '9.9.3');
    expect(info.selectableVersions.single.requiredPanelVersion, '9.9.5');
    expect(info.hasIncompatibleVersions, isTrue);
    // 安装必然被面板拒绝，界面据此不再展示“安装”按钮。
    expect(info.canInstall, isFalse);

    await expectLater(
      api.install('total'),
      throwsA(
        isA<BaotaPluginException>().having(
          (error) => error.message,
          'message',
          allOf(contains('9.9.5'), contains('9.9.3')),
        ),
      ),
    );

    final compatible = await api.find('total-ok');
    expect(compatible!.hasIncompatibleVersions, isFalse);
    expect(compatible.canInstall, isTrue);
    expect(compatible.supportedVersions, hasLength(1));
  });

  test('treats a status:true failure message as an install failure', () async {
    final api = BaotaPluginApi(client);

    await expectLater(
      api.install('mysql-fail', version: '5.7', minVersion: '5.7'),
      throwsA(
        isA<BaotaPluginException>().having(
          (error) => error.message,
          'message',
          contains('磁盘空间不足'),
        ),
      ),
    );
  });

  test('uninstalls a plugin by internal name', () async {
    final api = BaotaPluginApi(client);

    await api.uninstall('syssafe');

    expect(requests.map((r) => r.action), ['uninstall_plugin']);
    expect(requests.single.body['sName'], 'syssafe');
  });

  test(
    'downloads a plugin package and installs it through input_package',
    () async {
      final api = BaotaPluginApi(client);

      final result = await api.install('supervisor');

      expect(result.outcome, BaotaPluginInstallOutcome.packageReady);
      expect(result.needsInputPackage, isTrue);
      expect(result.pluginName, 'supervisor');
      expect(result.tmpPath, '/www/server/panel/temp/supervisor');
      expect(result.installOpt, 'i');
      expect(result.version, '3');
      expect(result.minVersion, '0.6');
      expect(requests.map((r) => r.action), [
        'get_soft_find',
        'install_plugin',
      ]);
      expect(requests.last.body['version'], '3');
      expect(requests.last.body['min_version'], '0.6');

      final message = await api.inputPackage(
        pluginName: result.pluginName,
        tmpPath: result.tmpPath,
        installOpt: result.installOpt,
      );

      expect(message, '安装成功!');
      expect(requests.last.action, 'input_package');
      expect(requests.last.body['tmp_path'], result.tmpPath);
      expect(requests.last.body['plugin_name'], 'supervisor');
      expect(requests.last.body['install_opt'], 'i');
    },
  );

  test('reads plugin package download progress', () async {
    final api = BaotaPluginApi(client);

    final speed = await api.downloadSpeed('supervisor');

    expect(speed, isNotNull);
    expect(speed!.percent, 50.0);
    expect(speed.downloadedBytes, 524288);
    expect(speed.totalBytes, 1048576);
    expect(speed.speedBytesPerSecond, 102400);
    expect(speed.remainingSeconds, 5);
    expect(await api.downloadSpeed('syssafe'), isNull);
  });

  test(
    'surfaces plugin package install failure logs as readable text',
    () async {
      final api = BaotaPluginApi(client);

      Object? error;
      try {
        await api.inputPackage(
          pluginName: 'bad',
          tmpPath: '/www/server/panel/temp/bad',
        );
      } catch (caught) {
        error = caught;
      }

      expect(error, isNotNull);
      final detail = baotaCleanInstallMessage(error);
      expect(detail, contains('安装失败'));
      expect(detail, contains('line2'));
      expect(detail, isNot(contains('<pre>')));
    },
  );
}
