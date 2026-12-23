import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_cron_api.dart';
import 'package:featherstack/data/api/baota/baota_database_api.dart';
import 'package:featherstack/data/api/baota/baota_file_api.dart';
import 'package:featherstack/data/api/baota_api.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';
import 'package:featherstack/data/dto/baota/baota_site_advanced_dtos.dart';
import 'package:featherstack/presentation/features/baota/widgets/baota_cron_form_sheet.dart';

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
        case 'GetRedirectList':
          request.response.write(
            jsonEncode([
              {
                'sitename': 'example.com',
                'redirectname': 'old',
                'tourl': 'https://new.example.com',
                'redirectdomain': ['example.com'],
                'redirectpath': '/old',
                'redirecttype': 'path',
                'type': 1,
                'domainorpath': 'path',
                'holdpath': 1,
              },
            ]),
          );
        case 'GetProxyList':
          request.response.write(
            jsonEncode([
              {
                'proxyname': 'api',
                'sitename': 'example.com',
                'proxydir': '/api',
                'proxysite': 'http://127.0.0.1:7001',
                'type': 1,
                'cache': 0,
                'cachetime': 0,
                'todomain': 'example.com',
              },
            ]),
          );
        case 'Get_Recycle_bin':
          request.response.write(
            jsonEncode({
              'status': true,
              'list': [
                {
                  'rname': '_bt_tmp_1',
                  'dname': '/www/a.txt',
                  'name': 'a.txt',
                  'time': 1700000000,
                  'size': 12,
                  'is_dir': false,
                },
              ],
            }),
          );
        case 'GetMysqlUser':
          request.response.write(
            jsonEncode([
              {
                'user': 'app_user',
                'list': [
                  {'host': '%', 'password': '有'},
                  {'host': 'localhost', 'password': '无'},
                ],
              },
            ]),
          );
        case 'GetLogs':
          request.response.write(jsonEncode({'status': true, 'msg': 'log ok'}));
        default:
          request.response.write(jsonEncode({'status': true, 'msg': 'ok'}));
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

  test('site redirect and proxy calls use panel fields', () async {
    final api = BaotaApi(client);

    final redirects = await api.getSiteRedirects('example.com');
    expect(redirects.single.name, 'old');
    expect(redirects.single.permanent, isTrue);
    expect(redirects.single.keepPath, isTrue);

    await api.createSiteRedirect(
      siteName: 'example.com',
      name: 'old',
      targetUrl: 'https://new.example.com',
      path: '/old',
      permanent: true,
      keepPath: false,
    );
    await api.updateSiteRedirect(
      siteName: 'example.com',
      name: 'old',
      targetUrl: 'https://another.example.com',
    );
    await api.deleteSiteRedirect(siteName: 'example.com', name: 'old');

    expect(requests[1].action, 'CreateRedirect');
    expect(requests[1].body['sitename'], 'example.com');
    expect(requests[1].body['redirectname'], 'old');
    expect(requests[1].body['tourl'], 'https://new.example.com');
    expect(requests[1].body['redirectpath'], '/old');
    expect(requests[1].body['type'], '1');
    expect(requests[1].body['holdpath'], '0');
    expect(requests[2].action, 'ModifyRedirect');
    expect(requests[3].action, 'DeleteRedirect');

    final proxies = await api.getSiteProxies('example.com');
    expect(proxies.single.name, 'api');
    expect(proxies.single.path, '/api');
    expect(proxies.single.targetUrl, 'http://127.0.0.1:7001');

    await api.createSiteProxy(
      siteName: 'example.com',
      name: 'api',
      path: '/api',
      targetUrl: 'http://127.0.0.1:7001',
    );
    await api.updateSiteProxy(
      siteName: 'example.com',
      name: 'api',
      path: '/v2',
      targetUrl: 'http://127.0.0.1:7002',
    );
    await api.deleteSiteProxy(siteName: 'example.com', name: 'api');

    expect(requests[5].action, 'CreateProxy');
    expect(requests[5].body['proxydir'], '/api');
    expect(requests[5].body['proxysite'], 'http://127.0.0.1:7001');
    expect(requests[5].body['type'], '1');
    expect(requests[6].action, 'ModifyProxy');
    expect(requests[7].action, 'RemoveProxy');
  });

  test('database create, delete and backup use documented fields', () async {
    final api = BaotaDatabaseApi(client);

    await api.createDatabase(
      name: 'app_db',
      username: 'app_user',
      password: 'test-password',
      remark: 'demo',
    );
    await api.deleteDatabase(id: '4', name: 'app_db', username: 'app_user');
    await api.backupDatabase('4');

    expect(requests[0].action, 'AddDatabase');
    expect(requests[0].body['sid'], '0');
    expect(requests[0].body['name'], 'app_db');
    expect(requests[0].body['db_user'], 'app_user');
    expect(requests[0].body['address'], '%');
    expect(requests[0].body['codeing'], 'utf8mb4');
    expect(requests[0].body['ps'], 'demo');

    expect(requests[1].action, 'DeleteDatabase');
    expect(requests[1].body['id'], '4');
    expect(requests[1].body['db_user'], 'app_user');

    expect(requests[2].action, 'ToBackup');
    expect(requests[2].body['id'], '4');
    expect(requests[2].body['sid'], '0');
  });

  test('mysql user list, add and delete use documented fields', () async {
    final api = BaotaDatabaseApi(client);

    final users = await api.listMysqlUsers();
    expect(users.single.name, 'app_user');
    expect(users.single.hosts.map((host) => host.host), ['%', 'localhost']);
    expect(users.single.hosts.first.hasPassword, isTrue);
    expect(users.single.hosts.last.hasPassword, isFalse);

    await api.addMysqlUser(
      username: 'report',
      password: '{{SECRET_jl2hd7pf}}',
      host: 'localhost',
    );
    await api.deleteMysqlUser(username: 'report', host: 'localhost');

    expect(requests[0].action, 'GetMysqlUser');
    expect(requests[0].body['sid'], '0');

    expect(requests[1].action, 'AddMysqlUser');
    expect(requests[1].body['username'], 'report');
    expect(requests[1].body['db_user'], 'report');
    expect(requests[1].body['address'], 'localhost');
    expect(requests[1].body['host'], 'localhost');

    expect(requests[2].action, 'DelMysqlUser');
    expect(requests[2].body['username'], 'report');
    expect(requests[2].body['host'], 'localhost');
  });

  test('cron create, edit, delete and logs use documented fields', () async {
    final api = BaotaCronApi(client);

    await api.createCronJob(
      name: 'backup',
      type: 'day',
      where1: '',
      hour: '7',
      minute: '9',
      shellType: 'toShell',
      command: 'echo hi',
      note: 'nightly',
    );
    await api.updateCronJob(
      id: '10',
      name: 'backup2',
      type: 'hour',
      where1: '',
      minute: '30',
      shellType: 'toShell',
      command: 'echo bye',
    );
    await api.createCronJob(
      name: 'hook',
      type: 'day',
      where1: '',
      hour: '1',
      minute: '2',
      shellType: 'toUrl',
      command: 'https://example.com/hook',
    );
    await api.deleteCronJob('10');
    await api.clearCronLogs('10');
    final logs = await api.getCronLogs('10');

    expect(requests[0].action, 'AddCrontab');
    expect(requests[0].body['type'], 'day');
    expect(requests[0].body['where1'], '');
    expect(requests[0].body['hour'], '7');
    expect(requests[0].body['minute'], '9');
    expect(requests[0].body['week'], '');
    expect(requests[0].body['sType'], 'toShell');
    expect(requests[0].body['sBody'], 'echo hi');
    expect(requests[0].body['sName'], 'nightly');
    expect(requests[0].body['urladdress'], '');

    expect(requests[1].action, 'modify_crond');
    expect(requests[1].body['id'], '10');
    expect(requests[1].body['type'], 'hour');
    expect(requests[1].body['minute'], '30');
    expect(requests[1].body['hour'], '');

    expect(requests[2].action, 'AddCrontab');
    expect(requests[2].body['sType'], 'toUrl');
    expect(requests[2].body['sBody'], '');
    expect(requests[2].body['urladdress'], 'https://example.com/hook');

    expect(requests[3].action, 'DelCrontab');
    expect(requests[4].action, 'DelLogs');
    expect(requests[4].body['id'], '10');
    expect(requests[5].action, 'GetLogs');
    expect(logs, 'log ok');

    await api.createCronJob(
      name: 'site backup',
      type: 'day',
      where1: '',
      hour: '3',
      minute: '30',
      shellType: 'site',
      command: '',
      target: 'example.com,xrbk.cn',
      note: 'keep 5',
      save: 5,
      exclusion: '*.log',
      backupTo: 'alioss',
    );
    final backup = requests.last;
    expect(backup.action, 'AddCrontab');
    expect(backup.body['sType'], 'site');
    expect(backup.body['hour'], '3');
    expect(backup.body['minute'], '30');
    expect(backup.body['sBody'], '*.log');
    expect(backup.body['sName'], 'example.com,xrbk.cn');
    expect(backup.body['rname'], 'keep 5');
    expect(backup.body['save'], '5');
    expect(backup.body['backupTo'], 'alioss');
  });

  test('recycle bin list, restore and toggle use documented fields', () async {
    final api = BaotaFileApi(client);

    final bin = await api.getRecycleBin();
    expect(bin.enabled, isTrue);
    expect(bin.items.single.name, 'a.txt');
    expect(bin.items.single.originalPath, '/www/a.txt');
    expect(bin.items.single.isDirectory, isFalse);

    await api.restoreRecycleItem('_bt_tmp_1');
    await api.toggleRecycleBin();
    await api.clearRecycleBin();

    expect(requests[0].action, 'Get_Recycle_bin');
    expect(requests[1].action, 'Re_Recycle_bin');
    expect(requests[1].body['path'], '_bt_tmp_1');
    expect(requests[2].action, 'Recycle_bin');
    expect(requests[3].action, 'Close_Recycle_bin');
  });

  test('redirect and proxy DTOs tolerate missing fields', () {
    final redirect = BaotaRedirectRule.fromJson({'redirectname': 'r'});
    expect(redirect.path, '/');
    expect(redirect.mode, 'path');
    expect(redirect.permanent, isFalse);

    final proxy = BaotaProxyRule.fromJson({'proxyname': 'p'});
    expect(proxy.path, '/');
    expect(proxy.enabled, isTrue);
  });

  test('disabled recycle bin status is data, not a request failure', () {
    final bin = BaotaRecycleBin.fromJson({'status': false, 'list': []});
    expect(bin.enabled, isFalse);
    expect(bin.items, isEmpty);
  });

  test('cron schedule validation follows the selected cycle', () {
    expect(baotaCronScheduleValid(cycle: 'minute-n', where1: 5), isTrue);
    expect(baotaCronScheduleValid(cycle: 'minute-n', where1: 0), isFalse);
    expect(baotaCronScheduleValid(cycle: 'minute-n', where1: 60), isFalse);
    expect(baotaCronScheduleValid(cycle: 'hour', minute: 30), isTrue);
    expect(baotaCronScheduleValid(cycle: 'hour', minute: 60), isFalse);
    expect(
      baotaCronScheduleValid(cycle: 'hour-n', where1: 2, minute: 30),
      isTrue,
    );
    expect(
      baotaCronScheduleValid(cycle: 'hour-n', where1: 0, minute: 0),
      isFalse,
    );
    expect(
      baotaCronScheduleValid(cycle: 'day', hour: 7, minute: 9),
      isTrue,
    );
    expect(
      baotaCronScheduleValid(cycle: 'day', hour: 24, minute: 9),
      isFalse,
    );
    expect(
      baotaCronScheduleValid(
        cycle: 'day-n',
        where1: 2,
        hour: 7,
        minute: 9,
      ),
      isTrue,
    );
    expect(
      baotaCronScheduleValid(cycle: 'day-n', where1: 0, hour: 7, minute: 9),
      isFalse,
    );
    expect(
      baotaCronScheduleValid(cycle: 'week', week: 7, hour: 7, minute: 9),
      isTrue,
    );
    expect(
      baotaCronScheduleValid(cycle: 'week', week: 8, hour: 7, minute: 9),
      isFalse,
    );
    expect(
      baotaCronScheduleValid(cycle: 'month', where1: 31, hour: 0, minute: 0),
      isTrue,
    );
    expect(
      baotaCronScheduleValid(cycle: 'month', where1: 0, hour: 0, minute: 0),
      isFalse,
    );
    expect(baotaCronScheduleValid(cycle: 'unknown', where1: 1), isFalse);
  });
}
