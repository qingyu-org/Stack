import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_fail2ban_api.dart';
import 'package:featherstack/data/api/baota/baota_plugin_call.dart';
import 'package:featherstack/data/api/baota/baota_syssafe_api.dart';
import 'package:featherstack/data/api/baota/baota_tamper_api.dart';
import 'package:featherstack/data/api/baota_api.dart';

class _Call {
  _Call(this.query, this.body);

  final Map<String, String> query;
  final Map<String, String> body;

  /// 客户端把 `action` 提到 query，插件名/方法留在表单体里。
  String get plugin => query['name'] ?? body['name'] ?? '';
  String get method => query['s'] ?? body['s'] ?? '';

  /// `/plugin` 分发的 action 是 `a`（插件名、方法在 `name` / `s` 里）。
  String get action {
    final raw = query['action'] ?? body['action'] ?? '';
    return plugin.isNotEmpty && (raw == 'a' || raw == 'plugin') ? 'a' : raw;
  }
}

bool _tamperSiteOpen = false;

/// 模拟真实面板：这两个方法在未配置时直接回空 body（不是 `""` JSON）。
bool _fail2banEmptyBody = false;

Object? _pluginResponse(_Call call) {
  if (call.plugin == 'tamper_proof') {
    switch (call.method) {
      case 'get_index':
        return {
          'open': true,
          'sites': [
            {
              'siteName': 'demo.example.com',
              'path': '/www/wwwroot/demo',
              'open': _tamperSiteOpen,
              'excludePath': ['cache'],
              'protectExt': ['php', 'js'],
              'total': {'total': 3, 'modify': 1},
            },
          ],
          'total': {'total': 3, 'modify': 1},
        };
      case 'get_site_find':
        return {
          'siteName': call.body['siteName'],
          'path': '/www/wwwroot/demo',
          'open': _tamperSiteOpen,
          'excludePath': ['cache'],
          'protectExt': ['php'],
        };
      case 'set_site_status':
        _tamperSiteOpen = !_tamperSiteOpen;
        return {'status': true, 'msg': '设置成功'};
    }
  }
  if (call.plugin == 'syssafe') {
    switch (call.method) {
      case 'get_safe_status':
        return {
          'open': true,
          'list': [
            {'key': 'ssh', 'name': 'SSH 登录加固', 'ps': '防止暴力破解', 'open': false},
          ],
        };
      case 'set_safe_status':
        return {'status': true, 'msg': 'ok'};
      case 'get_safe_config':
        return {
          'name': 'SSH 登录加固',
          'paths': [
            {
              'path': '/etc/ssh/sshd_config',
              'chattr': 'i',
              's_mode': '644',
              'd_mode': '600',
              'state': true,
            },
          ],
        };
    }
  }
  if (call.plugin == 'fail2ban') {
    switch (call.method) {
      case 'get_fail2ban_status':
        // 面板用 status 字段表示服务开关，false 是合法的业务值。
        if (_fail2banEmptyBody) return _emptyResponse;
        return false;
      case 'set_fail2ban_status':
        return {'status': true, 'msg': 'Successful startup'};
      case 'get_anti_info':
        // 只检查“插件不可用”的那个用例会先置空响应。
        if (_fail2banEmptyBody) return _emptyResponse;
        return {
          'server': [
            {
              'mode': 'sshd',
              'act': 'true',
              'maxretry': 5,
              'findtime': 600,
              'bantime': 3600,
              'port': '22',
            },
          ],
          'site': [],
          'cdn': {'setup': false, 'active': false},
        };
      case 'get_mode_list':
        return {
          'server': [
            {'service': 'sshd', 'port': '22'},
            {'service': 'mysql', 'port': '3306'},
            {'service': 'ftpd', 'port': '21'},
          ],
          'site': ['site-cc', 'site-scan'],
        };
      case 'set_anti':
        return {'status': true, 'msg': 'Successful setup'};
      case 'get_all_sitename':
        return {
          'demo.example.com': ['demo.example.com'],
          'blog.example.com': ['blog.example.com'],
        };
      case 'get_white_ip':
        if (_fail2banEmptyBody) return _emptyResponse;
        return '127.0.0.1\n10.0.0.1';
      case 'get_black_list':
        if (_fail2banEmptyBody) return _emptyResponse;
        return '';
      case 'set_white_ip':
        return {'status': true, 'msg': 'Added successfully'};
      case 'get_status':
        return {
          'status': true,
          'msg': {
            'currently_failed': '2',
            'total_failed': '5',
            'currently_banned': '1',
            'total_banned': '3',
            'banned_ip_list': ['1.2.3.4'],
          },
        };
    }
  }
  return {'status': false, 'msg': '插件不存在'};
}

class _EmptyResponse {
  const _EmptyResponse();
}

const _emptyResponse = _EmptyResponse();

void main() {
  late HttpServer server;
  late BaotaClient client;
  late List<_Call> calls;

  setUp(() async {
    calls = [];
    _tamperSiteOpen = false;
    _fail2banEmptyBody = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final bodyText = await utf8.decoder.bind(request).join();
      final body = bodyText.isEmpty
          ? <String, String>{}
          : Uri.splitQueryString(bodyText);
      final call = _Call(request.uri.queryParameters, body);
      calls.add(call);
      // 软件商店接口（`/plugin`）走 body 里的 action，旧插件接口走 query。
      if (request.uri.path.endsWith('/plugin')) {
        final pluginPayload = _pluginResponse(call) ?? {'status': false};
        // 空 body：模拟 `/plugin` 对未配置的白/黑名单什么都不回。
        if (pluginPayload is! _EmptyResponse) {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(pluginPayload));
        }
        await request.response.close();
        return;
      }
      final pluginPayload = call.action == 'a' ? _pluginResponse(call) : null;
      if (pluginPayload is _EmptyResponse) {
        // 空 body：模拟 `/plugin` 分发出错时面板什么都不回。
        request.response.headers.contentType = ContentType.json;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType.json;
      final payload = pluginPayload ?? {'status': true};
      request.response.write(jsonEncode(payload));
      await request.response.close();
    });
    client = BaotaClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'plugin-feature-test-key',
      userAgent: 'FeatherStack-Test',
    );
    client.clock = () => DateTime.fromMillisecondsSinceEpoch(1700000000123);
  });

  tearDown(() async {
    client.dispose();
    await server.close(force: true);
  });

  // 旧版网站监控报表（`total`）已从 App 移除，只保留新版 `monitor`；
  // 对应的接口、数据模型与页面一并删除，这里不再有相关用例。

  test('tamper plugin toggles site only when state differs', () async {
    final api = BaotaTamperApi(BaotaApi(client));

    final overview = await api.getOverview();
    expect(overview.serviceRunning, isTrue);
    expect(overview.sites.single.excludePaths, ['cache']);
    expect(overview.sites.single.counts.total, 3);

    await api.setSiteEnabled('demo.example.com', false);
    expect(calls.where((call) => call.method == 'set_site_status'), isEmpty);

    await api.setSiteEnabled('demo.example.com', true);
    expect(calls.where((call) => call.method == 'set_site_status').length, 1);
  });

  test('syssafe plugin toggles item only when state differs', () async {
    final api = BaotaSysSafeApi(BaotaApi(client));

    final status = await api.getStatus();
    expect(status.enabled, isTrue);
    expect(status.items.single.key, 'ssh');
    expect(status.items.single.enabled, isFalse);

    await api.setItemEnabled('ssh', false);
    expect(calls.where((call) => call.method == 'set_safe_status'), isEmpty);

    await api.setItemEnabled('ssh', true);
    final toggle = calls.lastWhere((call) => call.method == 'set_safe_status');
    expect(toggle.body['s_key'], 'ssh');

    final config = await api.getSafeConfig('ssh');
    expect(config.paths.single.path, '/etc/ssh/sshd_config');
    expect(config.paths.single.state, isTrue);
  });

  test('fail2ban plugin reads rules, banned IPs and saves whitelist', () async {
    final api = BaotaFail2banApi(BaotaApi(client));

    expect(await api.isRunning(), isFalse);
    await api.setRunning(true);
    expect(calls.last.method, 'set_fail2ban_status');
    expect(calls.last.body['type'], 'start');

    final anti = await api.getAntiInfo();
    expect(anti.server.single.mode, 'sshd');
    expect(anti.server.single.enabled, isTrue);
    expect(anti.server.single.maxRetry, 5);

    final status = await api.getRuleStatus('sshd');
    expect(status.available, isTrue);
    expect(status.currentlyBanned, 1);
    expect(status.bannedIps, ['1.2.3.4']);

    expect(await api.getWhiteIps(), ['127.0.0.1', '10.0.0.1']);
    await api.setWhiteIps(['127.0.0.1', '192.168.1.0/24']);
    expect(calls.last.method, 'set_white_ip');
    expect(calls.last.body['white_ip'], '127.0.0.1\n192.168.1.0/24');
  });

  test('fail2ban lists modes and creates/edits custom service rules', () async {
    final api = BaotaFail2banApi(BaotaApi(client));

    final modes = await api.getModeList();
    expect(modes.server.map((mode) => mode.service), ['sshd', 'mysql', 'ftpd']);
    expect(
      modes.server.firstWhere((mode) => mode.service == 'mysql').port,
      '3306',
    );

    await api.saveRule(
      mode: 'mysql',
      enabled: true,
      port: '3306',
      maxRetry: 3,
      findTime: 300,
      banTime: 1800,
      isNew: true,
    );
    expect(calls.last.method, 'set_anti');
    expect(calls.last.body['type'], 'add');
    expect(calls.last.body['mode'], 'mysql');
    expect(calls.last.body['act'], 'true');
    expect(calls.last.body['maxretry'], '3');
    expect(calls.last.body['findtime'], '300');
    expect(calls.last.body['bantime'], '1800');
    expect(calls.last.body['port'], '3306');

    final anti = await api.getAntiInfo();
    await api.setRuleEnabled(anti.server.single, false);
    expect(calls.last.method, 'set_anti');
    expect(calls.last.body['type'], 'edit');
    expect(calls.last.body['act'], 'false');
    expect(calls.last.body['maxretry'], '5');
    expect(calls.last.body['port'], '22');
  });

  test('fail2ban adds site protection rules', () async {
    final api = BaotaFail2banApi(BaotaApi(client));

    expect(await api.getSiteNames(), ['demo.example.com', 'blog.example.com']);

    await api.addSiteRule(
      site: 'demo.example.com',
      mode: 'site-cc',
      enabled: true,
      port: '80,443',
      maxRetry: 30,
      findTime: 300,
      banTime: 600,
    );
    expect(calls.last.method, 'set_anti');
    expect(calls.last.body['type'], 'add');
    expect(calls.last.body['mode'], 'demo.example.com-cc');
    expect(calls.last.body['act'], 'true');
    expect(calls.last.body['port'], '80,443');
    expect(calls.last.body.containsKey('dir'), isFalse);

    await api.addSiteRule(
      site: 'blog.example.com',
      mode: 'site-scan',
      enabled: false,
      port: '80,443',
      maxRetry: 20,
      findTime: 200,
      banTime: 1200,
      dir: '/www/wwwroot/blog\n/www/wwwroot/blog/wp-admin',
    );
    expect(calls.last.body['type'], 'add');
    expect(calls.last.body['mode'], 'blog.example.com-scan');
    expect(calls.last.body['act'], 'false');
    expect(calls.last.body['maxretry'], '20');
    expect(calls.last.body['findtime'], '200');
    expect(calls.last.body['bantime'], '1200');
    expect(
      calls.last.body['dir'],
      '/www/wwwroot/blog\n/www/wwwroot/blog/wp-admin',
    );

    await api.saveRule(
      mode: 'blog.example.com-scan',
      enabled: true,
      port: '80,443',
      maxRetry: 10,
      findTime: 100,
      banTime: 200,
      dir: '/www/wwwroot/blog/new-dir',
    );
    expect(calls.last.body['type'], 'edit');
    expect(calls.last.body['mode'], 'blog.example.com-scan');
    expect(calls.last.body['dir'], '/www/wwwroot/blog/new-dir');
  });

  test(
    'fail2ban keeps loading when white/black list bodies are empty',
    () async {
      final api = BaotaFail2banApi(BaotaApi(client));

      // 面板对未配置的白/黑名单直接回空 body，界面应显示空列表而不是加载失败；
      // 需要数据的状态接口正常返回。
      _fail2banEmptyBody = true;
      final white = await api.getWhiteIps();
      final black = await api.getBlackIps();
      _fail2banEmptyBody = false;
      expect(white, isEmpty);
      expect(black, isEmpty);

      expect(await api.isRunning(), isFalse);
      expect((await api.getAntiInfo()).server.single.mode, 'sshd');
    },
  );

  test('empty plugin dispatch response means plugin unavailable', () async {
    _fail2banEmptyBody = true;
    final api = BaotaFail2banApi(BaotaApi(client));

    // 必须拿到数据的调用仍应被识别为“插件不可用”，而不是格式异常。
    expect(api.getAntiInfo, throwsA(isA<BaotaPluginUnavailable>()));

    final call = BaotaPluginCall(BaotaApi(client), 'fail2ban');
    expect(
      () => call.map('get_anti_info'),
      throwsA(isA<BaotaPluginUnavailable>()),
    );
    // 显式允许空的调用拿到 {}，由调用方兜底。
    expect(await call.map('get_white_ip', const {}, true), isEmpty);
  });
}
