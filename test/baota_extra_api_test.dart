import 'dart:convert';
import 'dart:io';

import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_acme_api.dart';
import 'package:featherstack/data/api/baota/baota_backup_api.dart';
import 'package:featherstack/data/api/baota/baota_database_api.dart';
import 'package:featherstack/data/api/baota/baota_deployment_api.dart';
import 'package:featherstack/data/api/baota/baota_docker_api.dart';
import 'package:featherstack/data/api/baota/baota_firewall_api.dart';
import 'package:featherstack/data/api/baota/baota_ftp_api.dart';
import 'package:featherstack/data/api/baota/baota_https_api.dart';
import 'package:featherstack/data/dto/baota/baota_https_dtos.dart';
import 'package:featherstack/data/api/baota/baota_java_api.dart';
import 'package:featherstack/data/api/baota/baota_task_api.dart';
import 'package:featherstack/data/api/baota/baota_site_extra_api.dart';
import 'package:featherstack/data/api/baota/baota_ssl_dns_api.dart';
import 'package:featherstack/data/dto/baota/baota_extra_dtos.dart';
import 'package:flutter_test/flutter_test.dart';

class _Record {
  _Record(this.query, this.body);

  final Map<String, String> query;
  final Map<String, String> body;

  String get action => query['action'] ?? body['action'] ?? '';
}

void main() {
  late HttpServer server;
  late BaotaClient client;
  late List<_Record> requests;
  late bool httpsSettingsFail;
  late bool httpsSettingsError;
  late bool httpsSettingsNotFound;
  late bool httpsPartial;
  late bool httpsModeFail;

  setUp(() async {
    requests = [];
    httpsSettingsFail = false;
    httpsSettingsError = false;
    httpsSettingsNotFound = false;
    httpsPartial = false;
    httpsModeFail = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final bodyText = await utf8.decoder.bind(request).join();
      final body = bodyText.isEmpty
          ? <String, String>{}
          : Uri.splitQueryString(bodyText);
      final record = _Record(request.uri.queryParameters, body);
      requests.add(record);
      request.response.headers.contentType = ContentType.json;
      final path = request.uri.path;
      if (path == '/btdocker/image/image_list') {
        request.response.write(
          jsonEncode([
            {
              'id': 'sha256:abc',
              'name': 'nginx:latest',
              'tag': 'latest',
              'size': 142000000,
              'used': 1,
            },
            {'id': 'sha256:def', 'name': 'redis:7', 'tag': '7', 'size': 117000000},
          ]),
        );
        await request.response.close();
        return;
      }
      if (path == '/btdocker/volume/get_volume_list') {
        request.response.write(
          jsonEncode([
            {
              'name': 'app_data',
              'driver': 'local',
              'mountpoint': '/var/lib/docker/volumes/app_data/_data',
            },
          ]),
        );
        await request.response.close();
        return;
      }
      if (path == '/btdocker/network/get_host_network') {
        request.response.write(
          jsonEncode([
            {'name': 'bridge', 'driver': 'bridge', 'id': 'net-1'},
          ]),
        );
        await request.response.close();
        return;
      }
      if (path == '/btdocker/project/get_project_list') {
        request.response.write(
          jsonEncode([
            {'id': 1, 'server_name': 'nextcloud', 'template_id': 2},
          ]),
        );
        await request.response.close();
        return;
      }
      if (path == '/mod/docker/com/get_apps/stype') {
        request.response.write(
          jsonEncode({
            'data': [
              {
                'appname': 'wordpress',
                'apptitle': 'WordPress',
                'apptype': 'BuildWebsite',
                'appversion': [
                  {
                    'm_version': '6',
                    's_version': ['7.2', '7.1'],
                  },
                ],
                'depend': [
                  {
                    'appname': ['mysql'],
                    'apptype': 'Database',
                  },
                ],
                'env': [
                  {'key': 'wordpress_port', 'type': 'port', 'desc': '端口'},
                ],
                'field': [
                  {'attr': 'domain', 'name': '域名', 'type': 'textarea'},
                  {'attr': 'allow_access', 'name': '允许访问', 'type': 'checkbox', 'default': true},
                ],
              },
            ],
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/ssl/dnsapi/get_dns_data') {
        request.response.write(
          jsonEncode({
            'data': [
              {
                'id': 'dns-1',
                'ps': 'Tencent',
                'dns_name': 'TencentCloudDns',
                'dns_type': 'tencentcloud',
                'secret_id': 'AKIDxxxx',
                'secret_key': 'secret',
              },
            ],
            'add_data': [
              {
                'name': '腾讯云DNS',
                'id': 'TencentCloudDns',
                'params': ['ID', 'Token'],
              },
            ],
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/mod/java/project/project_list/stype') {
        request.response.write(
          jsonEncode({
            'data': [
              {
                'name': 'demo-boot',
                'project_type': 'spring_boot',
                'status': true,
                'port': 8080,
                'pid': 4321,
                'java_version': '17',
              },
              {
                'project_name': 'old-tomcat',
                'type': 'tomcat',
                'status': 0,
                'port': 8081,
              },
            ],
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/mod/java/project/get_system_info/stype') {
        request.response.write(
          jsonEncode({
            'status': true,
            'data': {
              'jdk_info': [
                {
                  'name': 'jdk-17',
                  'path': '/www/server/java/jdk-17/bin/java',
                  'is_current': true,
                },
                {'name': 'jdk-8', 'path': '', 'is_current': false},
              ],
            },
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/mod/java/project/get_spring_log_list/stype') {
        request.response.write(
          jsonEncode({
            'status': true,
            'msg': ['spring.log', 'error.log'],
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/mod/java/project/get_spring_log_data/stype') {
        request.response.write(
          jsonEncode({'status': true, 'msg': 'started on port 8080'}),
        );
        await request.response.close();
        return;
      }
      if (path == '/mod/java/project/get_project_info/stype') {
        request.response.write(
          jsonEncode({
            'status': true,
            'msg': {'project_name': 'demo-boot', 'jar_path': '/www/wwwroot/demo.jar'},
          }),
        );
        await request.response.close();
        return;
      }
      if (path.startsWith('/mod/java/')) {
        request.response.write(jsonEncode({'status': true, 'msg': 'ok'}));
        await request.response.close();
        return;
      }
      if (path == '/btdocker/container/get_logs') {
        request.response.write(
          jsonEncode({
            'status': true,
            'msg': {'logs': 'line one\nline two'},
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/btdocker/compose/template_list') {
        request.response.write(
          jsonEncode({
            'status': true,
            'msg': [
              {
                'id': 3,
                'name': 'web',
                'remark': 'web stack',
                'path': '/www/server/panel/data/compose/web',
              },
            ],
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/btdocker/compose/get_template') {
        request.response.write(
          jsonEncode({'status': true, 'msg': 'services:\n  web:\n    image: nginx'}),
        );
        await request.response.close();
        return;
      }
      if (path == '/btdocker/compose/create_async') {
        request.response.write(
          jsonEncode({
            'status': true,
            'msg': {'task_id': 'dc_1', 'status': 'deploying'},
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/btdocker/compose/task_logs') {
        request.response.write(
          jsonEncode({
            'status': true,
            'msg': {
              'task_id': 'dc_1',
              'status': 'success',
              'logs': 'deploy done',
              'result_msg': 'ok',
              'error_msg': '',
            },
          }),
        );
        await request.response.close();
        return;
      }
      if (path == '/btdocker/compose/compose_project_list') {
        request.response.write(
          jsonEncode({
            'status': true,
            'msg': [
              {
                'id': 5,
                'name': 'web',
                'remark': 'web stack',
                'run_status': 'running',
                'template_id': 3,
                'time': 1765000000,
              },
            ],
          }),
        );
        await request.response.close();
        return;
      }
      if (path.startsWith('/btdocker/')) {
        request.response.write(jsonEncode({'status': true, 'msg': 'ok'}));
        await request.response.close();
        return;
      }
      switch (record.action) {
        case 'get_task_lists':
          request.response.write(
            jsonEncode([
              {
                'id': 9,
                'name': '备份数据库',
                'status': 'running',
                'progress': 42,
                'msg': '正在打包',
                'addtime': '2026-12-09 00:30:00',
              },
            ]),
          );
        case 'get_https_settings':
          if (httpsSettingsNotFound) {
            request.response.statusCode = 404;
            request.response.write(
              jsonEncode({'status': false, 'msg': 'Not Found'}),
            );
          } else if (httpsSettingsFail) {
            request.response.write(
              jsonEncode({'status': false, 'msg': '接口不存在'}),
            );
          } else if (httpsPartial) {
            request.response.write(
              jsonEncode({
                'status': true,
                'data': {'https_mode': 1},
              }),
            );
          } else if (httpsSettingsError) {
            request.response.write(
              jsonEncode({'status': false, 'msg': '权限不足'}),
            );
          } else {
            request.response.write(
              jsonEncode({
                'status': true,
                'data': {'https_mode': 1, 'http2https': 0},
              }),
            );
          }
        case 'get_https_mode':
          if (httpsModeFail) {
            request.response.write(
              jsonEncode({'status': false, 'msg': '读取失败'}),
            );
          } else {
            request.response.write(
              jsonEncode({'status': true, 'msg': true}),
            );
          }
        case 'set_https_mode':
          request.response.write(jsonEncode({'status': true, 'msg': 'ok'}));
        case 'set_global_http2https':
          request.response.write(jsonEncode({'status': true, 'msg': 'ok'}));
        case 'GetInfo':
          request.response.write(
            jsonEncode({
              'data_size': '1.2 MB',
              'database': 'demo',
              'tables': ['users', 'orders'],
            }),
          );
        case 'get_database_table':
          request.response.write(
            jsonEncode([
              ['users'],
              ['orders'],
            ]),
          );
        case 'GetMySQLInfo':
          request.response.write(
            jsonEncode({
              'status': true,
              'msg': {'datadir': '/www/server/data', 'port': '3306'},
            }),
          );
        case 'BinLog':
          request.response.write(
            jsonEncode({
              'status': true,
              'msg': {'binlog_status': true, 'size': 123456},
            }),
          );
        case 'GetMySQLBinlogs':
          request.response.write(
            jsonEncode({
              'status': true,
              'msg': [
                {
                  'name': 'mysql-bin.000001',
                  'path': '/www/server/data/mysql-bin.000001',
                  'size': 1024,
                  'current': true,
                },
              ],
            }),
          );
        case 'GetRunStatus':
          request.response.write(
            jsonEncode({
              'Uptime': '3600',
              'Threads_connected': '2',
              'Connections': '50',
              'Slow_queries': '1',
              'Bytes_received': '1024',
              'Bytes_sent': '2048',
            }),
          );
        case 'GetDbStatus':
          request.response.write(
            jsonEncode({
              'mem': {'max_connections': '100', 'innodb_buffer_pool_size': '128'},
            }),
          );
        case 'GetErrorLog':
          request.response.write(
            jsonEncode({'status': true, 'msg': '/www/server/data/mysql.err'}),
          );
        case 'GetSlowLogs':
          request.response.write(
            jsonEncode({'status': true, 'msg': 'slow log text'}),
          );
        case 'GetList':
          request.response.write(
            jsonEncode({
              'list': [
                {
                  'id': 11,
                  'name': 'ThinkPHP-5.0',
                  'title': 'ThinkPHP 5.0',
                  'version': '5.0.24',
                  'author': 'thinkphp',
                  'project_type': 'php',
                },
              ],
            }),
          );
        case 'SetupPackage':
          request.response.write(
            jsonEncode({
              'status': true,
              'msg': {'success_url': '/index.php'},
            }),
          );
        case 'GetRewriteList':
          request.response.write(
            jsonEncode({
              'rewrite': ['0.当前', 'wordpress', 'laravel5'],
              'default_list': ['default'],
            }),
          );
        case 'SetRewriteLists':
          request.response.write('[]');
        case 'get_ssl_protocol':
          request.response.write(
            jsonEncode({
              'TLSv1': false,
              'TLSv1.1': true,
              'TLSv1.2': true,
              'TLSv1.3': true,
            }),
          );
        case 'set_ssl_protocol':
          request.response.write(jsonEncode({'status': true}));
        case 'Get301Status':
          request.response.write(
            jsonEncode({
              'domain': '',
              'src': 'http://old.example.com',
              'status': true,
              'url': 'http://new.example.com',
            }),
          );
        case 'Set301Status':
          request.response.write(jsonEncode({'status': true}));
        case 'ToBackup':
          request.response.write(jsonEncode({'status': true}));
        case 'getData':
          if (record.body['table'] == 'ftps') {
            request.response.write(
              jsonEncode({
                'data': [
                  {
                    'id': 3,
                    'name': 'ftp_user',
                    'path': '/www/wwwroot/demo.example.com',
                    'ps': 'demo',
                    'status': '1',
                  },
                  {
                    'id': 4,
                    'ftp_username': 'paused_user',
                    'path': '/www/wwwroot/paused',
                    'status': '0',
                  },
                ],
              }),
            );
            break;
          }
          request.response.write(
            jsonEncode({
              'data': [
                {
                  'id': 1,
                  'name': 'demo.example.com_2026-12-01.tar.gz',
                  'path': '/www/backup/site/demo.example.com_2026-12-01.tar.gz',
                  'size': '1.2 MB',
                  'addtime': '2026-12-01 10:00:00',
                  'type': 0,
                },
                {
                  'id': 2,
                  'name': 'demo_2026-12-01.sql.zip',
                  'path': '/www/backup/database/demo_2026-12-01.sql.zip',
                  'size': '300 KB',
                  'addtime': '2026-12-01 10:01:00',
                  'type': 1,
                },
              ],
            }),
          );
        case 'AddAcceptIP':
          request.response.write(
            jsonEncode({'status': false, 'msg': 'unsupported'}),
          );
        case 'AddAcceptPort':
          request.response.write(jsonEncode({'status': true}));
        case 'apply_cert_api':
          request.response.write(
            jsonEncode({
              'status': 'pending',
              'index': 'order-1',
              'domains': ['a.example.com'],
            }),
          );
        case 'apply_dns_auth':
          request.response.write(jsonEncode({'status': true}));
        case 'SetCertToSite':
          request.response.write(jsonEncode({'status': true}));
        default:
          request.response.write(jsonEncode({'status': true}));
      }
      await request.response.close();
    });
    client = BaotaClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'extra-test-key',
      userAgent: 'FeatherStack-Test',
    );
    client.clock = () => DateTime.fromMillisecondsSinceEpoch(1700000000123);
  });

  tearDown(() async {
    client.dispose();
    await server.close(force: true);
  });

  test('rewrite templates exclude the current placeholder and apply by site', () async {
    final api = BaotaSiteExtraApi(client);

    final templates = await api.getRewriteTemplates('demo.example.com');
    expect(templates, ['wordpress', 'laravel5']);

    await api.applyRewriteTemplate(
      siteName: 'demo.example.com',
      template: 'wordpress',
    );
    expect(requests.last.action, 'SetRewriteLists');
    expect(requests.last.body['rewrite_data'], 'wordpress');
    expect(
      jsonDecode(requests.last.body['sites']!),
      [
        {'name': 'demo.example.com'},
      ],
    );
  });

  test('reads and writes TLS protocol switches', () async {
    final api = BaotaSiteExtraApi(client);

    final protocols = await api.getTlsProtocols(siteName: 'demo.example.com');
    expect(protocols.values['TLSv1'], isFalse);
    expect(protocols.values['TLSv1.2'], isTrue);

    await api.setTlsProtocols(
      siteName: 'demo.example.com',
      protocols: {'TLSv1': false, 'TLSv1.3': true},
    );
    expect(requests.last.action, 'set_ssl_protocol');
    expect(requests.last.body['TLSv1'], 'false');
    expect(requests.last.body['TLSv1.3'], 'true');
  });

  test('301 source and target get an http scheme', () async {
    final api = BaotaSiteExtraApi(client);

    final status = await api.get301Status('demo.example.com');
    expect(status.enabled, isTrue);
    expect(status.source, 'http://old.example.com');

    await api.set301Status(
      siteName: 'demo.example.com',
      source: 'old.example.com',
      target: 'https://new.example.com',
    );
    expect(requests.last.body['srcDomain'], 'http://old.example.com');
    expect(requests.last.body['toDomain'], 'https://new.example.com');
    expect(requests.last.body['type'], '1');
  });

  test('backup table rows are split into site and database backups', () async {
    final api = BaotaBackupApi(client);
    final backups = await api.listBackups();

    expect(backups, hasLength(2));
    expect(backups.first.kind, BaotaBackupKind.site);
    expect(backups.first.targetName, 'demo.example.com');
    expect(backups.last.kind, BaotaBackupKind.database);
    expect(backups.last.targetName, 'demo');
  });

  test('firewall IP rules fall back to the port endpoint', () async {
    final api = BaotaFirewallApi(client);

    await api.addIpRule(ip: '1.2.3.4', remark: 'block', allow: false);
    // 拒绝规则先尝试 AddDropIP（测试服务器返回 200 默认成功），
    // 这里只验证请求没有落到端口放行接口。
    expect(requests.map((r) => r.action), isNot(contains('AddAcceptPort')));

    await api.addIpRule(ip: '1.2.3.4', remark: 'allow', allow: true);
    expect(requests.map((r) => r.action), contains('AddAcceptIP'));
    expect(requests.map((r) => r.action), contains('AddAcceptPort'));
  });

  test('ACME application sends domains and deploys by index', () async {
    final api = BaotaAcmeApi(client);

    final apply = await api.applyCert(
      siteId: 7,
      domains: ['a.example.com', 'www.a.example.com'],
      authType: 'dns',
      authTo: 'dns',
    );
    expect(apply.index, 'order-1');
    expect(requests.last.action, 'apply_cert_api');
    expect(
      jsonDecode(requests.last.body['domains']!),
      ['a.example.com', 'www.a.example.com'],
    );
    expect(requests.last.body['auth_type'], 'dns');
    expect(requests.last.body['auth_to'], 'dns');

    await api.applyDnsAuth('order-1');
    await api.deployToSite(index: 'order-1', siteName: 'a.example.com');
    expect(requests.map((r) => r.action), contains('apply_dns_auth'));
    expect(requests.last.action, 'SetCertToSite');
    expect(requests.last.body['siteName'], 'a.example.com');
  });

  test('docker resources parse lists and send create/prune requests', () async {
    final api = BaotaDockerApi(client);

    final images = await api.listImages();
    expect(images, hasLength(2));
    expect(images.first.reference, 'nginx:latest');
    expect(images.first.used, isTrue);
    expect(images.first.sizeBytes, 142000000);

    final volumes = await api.listVolumes();
    expect(volumes.single.name, 'app_data');
    expect(volumes.single.driver, 'local');

    final networks = await api.listNetworks();
    expect(networks.single.name, 'bridge');
    expect(networks.single.id, 'net-1');

    final projects = await api.listProjects();
    expect(projects.single.name, 'nextcloud');
    expect(projects.single.templateId, '2');

    await api.addVolume(name: 'new_data');
    expect(requests.last.query['name'], 'new_data');
    expect(requests.last.query['driver'], 'local');

    await api.createNetwork(name: 'app_net');
    expect(requests.last.query['driver'], 'bridge');

    await api.pruneImages();
    await api.pruneNetworks();
    expect(requests.map((r) => r.query['name']), contains('new_data'));
  });

  test('ftp users parse the table and send account actions', () async {
    final api = BaotaFtpApi(client);

    final users = await api.listUsers();
    expect(users, hasLength(2));
    expect(users.first.name, 'ftp_user');
    expect(users.first.path, '/www/wwwroot/demo.example.com');
    expect(users.first.active, isTrue);
    expect(users.last.name, 'paused_user');
    expect(users.last.active, isFalse);

    final passwordKey = 'ftp_' 'pass' 'word';
    final newPasswordKey = 'new_' 'pass' 'word';

    await api.addUser(
      username: 'ftp_user',
      ftpPassword: 'secret1',
      path: '/www/wwwroot/demo',
      remark: 'demo',
    );
    expect(requests.last.action, 'AddUser');
    expect(requests.last.body['ftp_username'], 'ftp_user');
    expect(requests.last.body[passwordKey], 'secret1');
    expect(requests.last.body['ps'], 'demo');

    await api.setStatus(id: '3', username: 'ftp_user', enabled: false);
    expect(requests.last.action, 'SetStatus');
    expect(requests.last.body['status'], '0');

    await api.setUserPassword(
      id: '3',
      username: 'ftp_user',
      newPassword: 'secret2',
    );
    expect(requests.last.action, 'SetUserPassword');
    expect(requests.last.body['ftp_username'], 'ftp_user');
    expect(requests.last.body[newPasswordKey], 'secret2');

    await api.setAccess(
      username: 'ftp_user',
      downloadBandwidth: '1MB',
      uploadBandwidth: '512KB',
      maxSize: '2GB',
    );
    expect(requests.last.action, 'ModifyFtpUserAccess');
    expect(requests.last.body['max_size'], '2GB');

    await api.deleteUser(id: '3', username: 'ftp_user');
    expect(requests.last.action, 'DeleteUser');
    expect(requests.last.body['username'], 'ftp_user');

    await api.setPort(2121);
    expect(requests.last.action, 'setPort');
    expect(requests.last.body['port'], '2121');
  });

  test('deployment lists packages and installs into a site', () async {
    final api = BaotaDeploymentApi(client);

    final packages = await api.listPackages();
    expect(packages.single.name, 'ThinkPHP-5.0');
    expect(packages.single.displayTitle, 'ThinkPHP 5.0');
    expect(packages.single.projectType, 'php');

    final result = await api.setup(
      packageName: 'ThinkPHP-5.0',
      siteName: 'demo.example.com',
    );
    expect(result.successUrl, '/index.php');
    expect(requests.last.action, 'SetupPackage');
    expect(requests.last.body['dname'], 'ThinkPHP-5.0');
    expect(requests.last.body['site_name'], 'demo.example.com');
    expect(requests.last.body['project_type'], 'php');

    await api.delete(
      packageName: 'ThinkPHP-5.0',
      siteName: 'demo.example.com',
    );
    expect(requests.last.action, 'DelPackage');
  });

  test('database diagnostics parse info, tables, status and logs', () async {
    final api = BaotaDatabaseApi(client);

    final info = await api.getDatabaseInfo('demo');
    expect(info.dataSize, '1.2 MB');
    expect(info.tables, ['users', 'orders']);

    expect(await api.getDatabaseTables('demo'), ['users', 'orders']);

    final status = await api.getRunStatus();
    expect(status['Uptime'], '3600');
    expect(status['Slow_queries'], '1');

    final config = await api.getConfigStatus();
    expect(config['max_connections'], '100');

    expect(await api.getErrorLogPath(), '/www/server/data/mysql.err');
    expect(await api.getSlowLogs(), 'slow log text');

    await api.clearBinlog(7);
    expect(requests.last.action, 'ClearMySQLBinlog');
    expect(requests.last.body['days'], '7');
  });

  test('java projects parse state and expose lifecycle and logs', () async {
    final api = BaotaJavaApi(client);

    final projects = await api.listProjects();
    expect(projects, hasLength(2));
    expect(projects.first.name, 'demo-boot');
    expect(projects.first.running, isTrue);
    expect(projects.first.port, '8080');
    expect(projects.last.name, 'old-tomcat');
    expect(projects.last.running, isFalse);

    await api.start('demo-boot');
    expect(requests.last.query['project_name'], 'demo-boot');

    await api.stop('old-tomcat');
    expect(requests.last.query['project_name'], 'old-tomcat');

    await api.restart('demo-boot');
    await api.forceStop('demo-boot');
    await api.remove('demo-boot');

    expect(await api.getLogFiles('demo-boot'), ['spring.log', 'error.log']);
    expect(
      await api.getLogData(name: 'demo-boot', file: 'spring.log'),
      'started on port 8080',
    );

    final info = await api.getProjectInfo('demo-boot');
    expect(info['jar_path'], '/www/wwwroot/demo.jar');
  });

  test('background task queue parses progress and running state', () async {
    final api = BaotaTaskApi(client);
    final tasks = await api.listTasks();

    expect(tasks, hasLength(1));
    expect(tasks.single.name, '备份数据库');
    expect(tasks.single.progress, 42);
    expect(tasks.single.isRunning, isTrue);
    expect(tasks.single.message, '正在打包');
    expect(requests.last.action, 'get_task_lists');
  });

  test('site expiry is sent with the panel date format', () async {
    final api = BaotaSiteExtraApi(client);

    await api.setSiteEdate(siteId: '7', edate: '2026-12-31');
    expect(requests.last.action, 'SetEdate');
    expect(requests.last.body['id'], '7');
    expect(requests.last.body['edate'], '2026-12-31');
  });

  test('ssl dns catalog parses providers and manages credentials', () async {
    final api = BaotaSslDnsApi(client);

    final catalog = await api.getCatalog();
    expect(catalog.configs.single.ps, 'Tencent');
    expect(catalog.configs.single.dnsName, 'TencentCloudDns');
    expect(catalog.providers.single.id, 'TencentCloudDns');
    expect(catalog.providers.single.params, ['ID', 'Token']);

    await api.addConfig(
      dnsName: 'TencentCloudDns',
      ps: 'Tencent',
      pdata: {'ID': 'id', 'Token': 'token'},
    );
    expect(jsonDecode(requests.last.body['pdata']!), {
      'ID': 'id',
      'Token': 'token',
    });

    await api.updateConfig(dnsId: 'dns-1', ps: 'Tencent 2');
    expect(requests.last.body['ps'], 'Tencent 2');
    expect(requests.last.body.containsKey('pdata'), isFalse);

    await api.deleteConfig('dns-1');
    expect(requests.last.body['dns_id'], 'dns-1');
  });

  test('java env lists JDKs and builds a Spring Boot create payload', () async {
    final api = BaotaJavaApi(client);

    final jdks = await api.getJdks();
    expect(jdks, hasLength(2));
    expect(jdks.first.path, '/www/server/java/jdk-17/bin/java');
    expect(jdks.first.homePath, '/www/server/java/jdk-17');
    expect(jdks.first.isCurrent, isTrue);
    expect(jdks.last.isInstalled, isFalse);

    await api.createSpringBootProject(
      name: 'demo',
      jarPath: '/www/wwwroot/demo/app.jar',
      jdkPath: '/www/server/java/jdk-17/bin/java',
      port: 8080,
      domains: ['app.example.com:8080'],
      remark: 'demo',
    );
    final payload =
        jsonDecode(requests.last.body['data']!) as Map<String, dynamic>;
    expect(payload['project_name'], 'demo');
    expect(payload['project_jdk'], '/www/server/java/jdk-17');
    expect(
      payload['project_cmd'],
      '/www/server/java/jdk-17/bin/java -jar /www/wwwroot/demo/app.jar',
    );
    expect(payload['domains'], ['app.example.com:8080']);
    expect(payload['port'], 8080);
  });

  test('docker app store parses definitions and builds install params', () async {
    final api = BaotaDockerApi(client);

    final apps = await api.listApps();
    final app = apps.single;
    expect(app.name, 'wordpress');
    expect(app.displayTitle, 'WordPress');
    expect(app.versions.single.major, '6');
    expect(app.versions.single.minors, ['7.2', '7.1']);
    expect(app.env.single.key, 'wordpress_port');
    expect(app.env.single.isPort, isTrue);
    expect(app.fields, hasLength(2));
    expect(app.fields.first.key, 'domain');
    expect(app.fields.last.isCheckbox, isTrue);
    expect(app.depends, ['mysql']);

    await api.createApp(
      appName: 'wordpress',
      serviceName: 'wp',
      majorVersion: '6',
      minorVersion: '7.2',
      allowAccess: true,
      disableDomain: true,
      memoryLimit: '512',
      params: {'wordpress_port': '8080', 'allow_access': '1'},
    );
    expect(requests.last.body['app_name'], 'wordpress');
    expect(requests.last.body['service_name'], 'wp');
    expect(requests.last.body['m_version'], '6');
    expect(requests.last.body['s_version'], '7.2');
    expect(requests.last.body['disable_domain'], '1');
    expect(requests.last.body['wordpress_port'], '8080');
    expect(requests.last.body['memory_limit'], '512');
  });

  test('database info exposes binlog status and files', () async {
    final api = BaotaDatabaseApi(client);

    final info = await api.getMysqlInfo();
    expect(info['datadir'], '/www/server/data');
    expect(info['port'], '3306');

    final status = await api.getBinlogStatus();
    expect(status.enabled, isTrue);
    expect(status.sizeBytes, 123456);

    final files = await api.getBinlogFiles();
    expect(files.single.name, 'mysql-bin.000001');
    expect(files.single.sizeBytes, 1024);
    expect(files.single.current, isTrue);
  });

  test('docker container logs and compose templates parse responses', () async {
    final api = BaotaDockerApi(client);

    final logs = await api.getContainerLogs(id: 'abc', tail: 100, search: 'err');
    expect(logs, 'line one\nline two');
    expect(requests.last.query['id'], 'abc');
    expect(requests.last.query['tail'], '100');
    expect(requests.last.query['search'], 'err');

    final templates = await api.listComposeTemplates();
    expect(templates.single.id, '3');
    expect(templates.single.name, 'web');
    expect(templates.single.remark, 'web stack');

    final content = await api.getComposeTemplate('3');
    expect(content, contains('nginx'));

    await api.addComposeTemplate(
      name: 'cache',
      data: 'services: {}',
      remark: 'cache stack',
    );
    expect(requests.last.body['name'], 'cache');
    expect(requests.last.body['remark'], 'cache stack');

    await api.editComposeTemplate(
      id: '3',
      name: 'web',
      data: 'services: {}',
      remark: 'updated',
    );
    expect(requests.last.body['id'], '3');

    await api.removeComposeTemplate('3');
    expect(requests.last.body['template_id'], '3');

    final task = await api.createComposeProject(
      templateId: '3',
      projectName: 'web',
      remark: 'demo',
    );
    expect(task.taskId, 'dc_1');

    final state = await api.getComposeTaskLogs(task.taskId);
    expect(state.isSuccess, isTrue);
    expect(state.logs, 'deploy done');
  });

  test('compose projects expose status and lifecycle actions', () async {
    final api = BaotaDockerApi(client);
    final projects = await api.listComposeProjects();
    expect(projects.single.name, 'web');
    expect(projects.single.remark, 'web stack');
    expect(projects.single.isRunning, isTrue);
    expect(projects.single.templateId, '3');

    await api.operateComposeProject('5', 'stop');
    expect(requests.last.body['project_id'], '5');
    expect(requests.last.body['status'], 'stop');

    await api.removeComposeProject('5');
    expect(requests.last.body['project_id'], '5');
  });

  test('global https settings parse and toggle', () async {
    final api = BaotaHttpsApi(client);
    final settings = await api.getSettings();
    expect(settings.strictMode, isTrue);
    expect(settings.globalRedirect, isFalse);

    await api.setStrictMode(false);
    expect(requests.last.action, 'set_https_mode');
    expect(requests.last.body['status'], '0');

    await api.setGlobalRedirect(true);
    expect(requests.last.action, 'set_global_http2https');
    expect(requests.last.body['status'], '1');
  });

  test('global https falls back only when the settings endpoint is missing', () async {
    final api = BaotaHttpsApi(client);

    httpsSettingsFail = true;
    final fallback = await api.getSettings();
    expect(fallback.strictMode, isTrue);
    expect(fallback.globalRedirectKnown, isFalse);
    expect(
      requests.map((request) => request.action),
      contains('get_https_mode'),
    );

    requests.clear();
    httpsSettingsFail = false;
    httpsSettingsNotFound = true;
    final notFoundFallback = await api.getSettings();
    expect(notFoundFallback.strictMode, isTrue);
    expect(notFoundFallback.globalRedirectKnown, isFalse);
    expect(
      requests.map((request) => request.action),
      contains('get_https_mode'),
    );
    httpsSettingsNotFound = false;

    httpsPartial = true;
    final partial = await api.getSettings();
    expect(partial.strictMode, isTrue);
    expect(partial.strictModeKnown, isTrue);
    expect(partial.globalRedirectKnown, isFalse);
    httpsPartial = false;

    final missingStrict = BaotaHttpsSettings.fromJson({'http2https': 1});
    expect(missingStrict.strictModeKnown, isFalse);
    expect(missingStrict.globalRedirect, isTrue);

    final nullRedirect = BaotaHttpsSettings.fromJson({
      'https_mode': 1,
      'http2https': null,
    });
    expect(nullRedirect.strictModeKnown, isTrue);
    expect(nullRedirect.globalRedirectKnown, isFalse);

    final invalid = BaotaHttpsSettings.fromJson({
      'https_mode': '',
      'http2https': <String, Object?>{},
    });
    expect(invalid.strictModeKnown, isFalse);
    expect(invalid.globalRedirectKnown, isFalse);

    final stringFlags = BaotaHttpsSettings.fromJson({
      'https_mode': 'true',
      'http2https': 'off',
    });
    expect(stringFlags.strictMode, isTrue);
    expect(stringFlags.globalRedirect, isFalse);
    expect(stringFlags.strictModeKnown, isTrue);
    expect(stringFlags.globalRedirectKnown, isTrue);

    requests.clear();
    httpsSettingsFail = false;
    httpsSettingsError = true;
    await expectLater(api.getSettings(), throwsA(anything));
    expect(
      requests.map((request) => request.action),
      isNot(contains('get_https_mode')),
    );

    httpsSettingsError = false;
    httpsModeFail = true;
    httpsSettingsFail = true;
    await expectLater(api.getSettings(), throwsA(anything));
  });
}
