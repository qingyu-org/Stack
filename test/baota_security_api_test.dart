import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_firewall_api.dart';
import 'package:featherstack/data/api/baota/baota_ssh_security_api.dart';

class _Record {
  _Record(this.path, this.query, this.body);

  final String path;
  final Map<String, String> query;
  final Map<String, String> body;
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
      requests.add(
        _Record(request.uri.path, request.uri.queryParameters, body),
      );
      request.response.headers.contentType = ContentType.json;

      final action = request.uri.queryParameters['action'] ?? '';
      switch (request.uri.path) {
        case '/firewall':
          if (action == 'GetSshInfo') {
            request.response.write(
              jsonEncode({
                'port': '2222',
                'status': '1',
                'ping': '0',
                'firewall_status': '1',
              }),
            );
          } else {
            request.response.write(jsonEncode({'status': true}));
          }
        case '/data':
          request.response.write(
            jsonEncode({
              'data': [
                {'id': 3, 'port': '80', 'ps': 'HTTP', 'addtime': '2026-01-01'},
                {'id': 4, 'port': '1.2.3.4', 'ps': 'office', 'addtime': ''},
              ],
            }),
          );
        case '/ssh_security':
          if (action == 'get_config') {
            request.response.write(
              jsonEncode({
                'password': 'no',
                'pubkey': 'yes',
                'rsa_auth': 'yes',
                'root_login_type': 'without-password',
                'root_login_types': {
                  'yes': '允许',
                  'no': '禁止',
                  'without-password': '仅密钥',
                },
              }),
            );
          } else if (action == 'san_ssh_security') {
            request.response.write(
              jsonEncode({
                'num': 1,
                'result': [
                  {
                    'name': 'SSH 端口',
                    'harm': '默认端口风险',
                    'repaired': '0',
                    'Suggestions': '修改默认端口',
                  },
                ],
              }),
            );
          } else {
            request.response.write(jsonEncode({'status': true}));
          }
        default:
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

  test('firewall status parses string flags', () async {
    final status = await BaotaFirewallApi(client).getStatus();

    expect(status.sshPort, 2222);
    expect(status.sshEnabled, isTrue);
    expect(status.pingEnabled, isFalse);
    expect(status.firewallEnabled, isTrue);
  });

  test('firewall rules come from the data table', () async {
    final rules = await BaotaFirewallApi(client).listRules();

    expect(rules, hasLength(2));
    expect(rules.first.port, '80');
    expect(rules.first.remark, 'HTTP');
    expect(rules.first.isIpRule, isFalse);
    expect(rules.last.isIpRule, isTrue);
    expect(requests.single.path, '/data');
    expect(requests.single.body['table'], 'firewall');
  });

  test('adding and deleting ports sends the documented fields', () async {
    final api = BaotaFirewallApi(client);

    await api.addPort(port: '8080', remark: 'app');
    await api.deleteRule(id: '3', port: '80');

    expect(requests[0].query['action'], 'AddAcceptPort');
    expect(requests[0].body['port'], '8080');
    expect(requests[0].body['ps'], 'app');
    expect(requests[1].query['action'], 'DelAcceptPort');
    expect(requests[1].body['id'], '3');
    expect(requests[1].body['port'], '80');
  });

  test('ping and SSH switches use the inverted panel semantics', () async {
    final api = BaotaFirewallApi(client);

    await api.setPingEnabled(true);
    await api.setSshEnabled(false);
    await api.setSshEnabled(true);

    expect(requests[0].query['action'], 'SetPing');
    expect(requests[0].body['status'], '1');
    expect(requests[1].query['action'], 'SetSshStatus');
    expect(requests[1].body['status'], '1');
    expect(requests[2].body['status'], '0');
  });

  test(
    'firewall toggle is skipped when already in the desired state',
    () async {
      await BaotaFirewallApi(client).setFirewallEnabled(true, current: true);

      expect(requests, isEmpty);
    },
  );

  test('SSH config maps login flags and root login types', () async {
    final config = await BaotaSshSecurityApi(client).getConfig();

    expect(config.passwordLogin, isFalse);
    expect(config.pubkeyLogin, isTrue);
    expect(config.rsaAuth, isTrue);
    expect(config.rootLoginType, 'without-password');
    expect(config.rootLoginTypes['yes'], '允许');
  });

  test('SSH scan parses repaired flag and suggestion', () async {
    final items = await BaotaSshSecurityApi(client).scan();

    expect(items, hasLength(1));
    expect(items.single.name, 'SSH 端口');
    expect(items.single.repaired, isFalse);
    expect(items.single.suggestion, '修改默认端口');
  });
}
