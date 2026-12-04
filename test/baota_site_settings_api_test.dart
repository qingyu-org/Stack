import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota_api.dart';
import 'package:featherstack/data/dto/baota/baota_site_settings_dto.dart';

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
        case 'GetSitePHPVersion':
          request.response.write(jsonEncode({'phpversion': '82'}));
        case 'GetPHPVersion':
          request.response.write(
            jsonEncode([
              {'version': '00', 'name': '静态', 'status': true},
              {'version': '82', 'name': 'PHP-82', 'status': true},
            ]),
          );
        case 'GetIndex':
          request.response.write(jsonEncode('index.html,index.php'));
        case 'GetSiteRunPath':
          request.response.write(
            jsonEncode({
              'runPath': '/public',
              'dirs': ['/', '/public'],
            }),
          );
        case 'GetLimitNet':
          request.response.write(
            jsonEncode({'perserver': 100, 'perip': 10, 'limit_rate': 512}),
          );
        case 'GetHasPwd':
          request.response.write(jsonEncode(true));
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

  test('site settings read calls map to the documented actions', () async {
    final api = BaotaApi(client);

    final php = await api.getSitePhpVersion('example.com');
    final versions = await api.getPhpVersions();
    final index = await api.getSiteIndex(7);
    final runPath = await api.getSiteRunPath(7);
    final limit = await api.getSiteLimitNet(7);
    final hasPwd = await api.getSiteHasPwd(7);

    expect(php['phpversion'], '82');
    expect(versions, hasLength(2));
    expect(index, ['index.html', 'index.php']);
    expect(runPath['runPath'], '/public');
    expect(limit['perserver'], 100);
    expect(hasPwd, isTrue);
    expect(requests.map((r) => r.action), [
      'GetSitePHPVersion',
      'GetPHPVersion',
      'GetIndex',
      'GetSiteRunPath',
      'GetLimitNet',
      'GetHasPwd',
    ]);
    expect(requests.first.body['siteName'], 'example.com');
  });

  test('site settings writes send the panel field names', () async {
    final api = BaotaApi(client);

    await api.setSitePhpVersion(id: 7, siteName: 'example.com', version: '82');
    await api.setSiteIndex(7, ['index.html', 'index.php']);
    await api.setSiteRunPath(7, '/public');
    await api.setSiteLimitNet(id: 7, perServer: 100, perIp: 10, rateKb: 512);
    await api.closeSiteLimitNet(7);
    await api.setSiteHasPwd(
      id: 7,
      siteName: 'example.com',
      username: 'user',
      password: 'secret',
    );
    await api.closeSiteHasPwd(id: 7, siteName: 'example.com');

    expect(requests[0].action, 'SetPHPVersion');
    expect(requests[0].body['version'], '82');
    expect(requests[1].body['Index'], 'index.html,index.php');
    expect(requests[2].body['runPath'], '/public');
    expect(requests[3].body['perserver'], '100');
    expect(requests[3].body['perip'], '10');
    expect(requests[3].body['limit_rate'], '512');
    expect(requests[4].action, 'CloseLimitNet');
    expect(requests[5].action, 'SetHasPwd');
    expect(requests[5].body['username'], 'user');
    expect(requests[5].body['password'], 'secret');
    expect(requests[6].action, 'CloseHasPwd');
  });

  test('site settings snapshot parses versions and limits', () {
    final settings = BaotaSiteSettings.fromResponses(
      phpJson: const {'phpversion': '82'},
      phpVersionsJson: const [
        {'version': '00', 'name': '静态', 'status': true},
        {'version': '82', 'name': 'PHP-82', 'status': true},
      ],
      indexFiles: const ['index.html'],
      runPathJson: const {
        'runPath': '/public',
        'dirs': ['/', '/public'],
      },
      limitJson: const {'perserver': 100, 'perip': 10, 'limit_rate': 512},
      passwordEnabled: true,
    );

    expect(settings.phpVersion, '82');
    expect(settings.phpVersions.last.displayVersion, '8.2');
    expect(settings.phpVersions.first.isStatic, isTrue);
    expect(settings.runDirs, ['/', '/public']);
    expect(settings.limitEnabled, isTrue);
    expect(settings.perServerLimit, 100);
    expect(settings.passwordEnabled, isTrue);
    expect(settings.phpLoaded, isTrue);
    expect(settings.phpVersionsLoaded, isTrue);
    expect(settings.indexLoaded, isTrue);
    expect(settings.runPathLoaded, isTrue);
    expect(settings.limitLoaded, isTrue);
    expect(settings.passwordLoaded, isTrue);
  });
}
