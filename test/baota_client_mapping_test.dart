import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_auth.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_docker_api.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';
import 'package:featherstack/data/services/baota_probe_service.dart';

typedef _Handler =
    Future<void> Function(
      HttpRequest request,
      Map<String, String> query,
      Map<String, String> body,
    );

class _Recorded {
  _Recorded(this.method, this.path, this.query, this.body);

  final String method;
  final String path;
  final Map<String, String> query;
  final Map<String, String> body;
}

class _Server {
  _Server(this.server, this._handler);

  final HttpServer server;
  final _Handler _handler;
  final List<_Recorded> requests = [];

  static Future<_Server> start(_Handler handler) async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final instance = _Server(http, handler);
    instance._listen();
    return instance;
  }

  String get baseUrl => 'http://127.0.0.1:${server.port}';

  Future<void> _listen() async {
    await for (final request in server) {
      final bodyText = await utf8.decoder.bind(request).join();
      final body = bodyText.isEmpty
          ? <String, String>{}
          : Uri.splitQueryString(bodyText);
      requests.add(
        _Recorded(
          request.method,
          request.uri.path,
          request.uri.queryParameters,
          body,
        ),
      );
      await _handler(request, request.uri.queryParameters, body);
      await request.response.close();
    }
  }

  Future<void> close() => server.close(force: true);
}

BaotaClient _client(_Server server) {
  final client = BaotaClient(
    baseUrl: server.baseUrl,
    apiKey: 'test-api-key',
    userAgent: 'FeatherStack-Test',
    requestTimeout: const Duration(seconds: 2),
  );
  client.clock = () => DateTime.fromMillisecondsSinceEpoch(1700000000123);
  return client;
}

Future<void> _writeJson(HttpRequest request, Object? value) async {
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(value));
}

void main() {
  group('BaotaClient error mapping', () {
    late _Server server;
    late BaotaClient client;

    tearDown(() async {
      client.dispose();
      await server.close();
    });

    test('maps HTTP 500 to a server failure with its status code', () async {
      server = await _Server.start((request, _, _) async {
        request.response.statusCode = 500;
        request.response.write('boom');
      });
      client = _client(server);

      await expectLater(
        client.postForm('/system', query: {'action': 'GetSystemTotal'}),
        throwsA(
          isA<BaotaException>()
              .having((e) => e.kind, 'kind', BaotaFailureKind.server)
              .having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });

    test('maps a generic status:false body to a business failure', () async {
      server = await _Server.start((request, _, _) async {
        await _writeJson(request, {
          'status': false,
          'msg': 'something went wrong',
        });
      });
      client = _client(server);

      await expectLater(
        client.postForm('/site', query: {'action': 'GetSiteList'}),
        throwsA(
          isA<BaotaException>()
              .having((e) => e.kind, 'kind', BaotaFailureKind.business)
              .having((e) => e.message, 'message', 'something went wrong')
              .having(
                (e) => e.rawMessage,
                'rawMessage',
                'something went wrong',
              ),
        ),
      );
    });

    test('classifies an unsupported message as unsupported', () async {
      server = await _Server.start((request, _, _) async {
        await _writeJson(request, {'status': false, 'msg': '接口不存在'});
      });
      client = _client(server);

      await expectLater(
        client.postForm('/mod/docker/container/get_list'),
        throwsA(
          isA<BaotaException>().having(
            (e) => e.kind,
            'kind',
            BaotaFailureKind.unsupported,
          ),
        ),
      );
    });

    test(
      'treats the string "0" status as a rejection with a default text',
      () async {
        server = await _Server.start((request, _, _) async {
          await _writeJson(request, {'status': '0', 'msg': ''});
        });
        client = _client(server);

        await expectLater(
          client.postForm('/crontab', query: {'action': 'StopCron'}),
          throwsA(
            isA<BaotaException>()
                .having((e) => e.kind, 'kind', BaotaFailureKind.business)
                .having((e) => e.message, 'message', '面板拒绝了该请求'),
          ),
        );
      },
    );

    test('returns decoded lists and empty bodies unchanged', () async {
      server = await _Server.start((request, _, _) async {
        if (request.uri.path == '/site') {
          await _writeJson(request, [
            {'id': 1, 'name': 'example.com'},
          ]);
        } else {
          request.response.headers.contentType = ContentType.json;
        }
      });
      client = _client(server);

      final list = await client.postForm('/site');
      expect(list, isA<List<dynamic>>());
      expect((list as List).single, containsPair('name', 'example.com'));

      final empty = await client.postForm('/system');
      expect(empty, isNull);
    });
  });

  group('BaotaClient signing', () {
    test(
      'signed GET merges caller query but cannot forge the signature',
      () async {
        final server = await _Server.start((request, _, _) async {
          await _writeJson(request, {'status': true});
        });
        final client = _client(server);
        try {
          await client.getSigned(
            '/btdocker/container/get_list',
            query: {
              'action': 'list',
              'foo': 'bar',
              'request_time': '1',
              'request_token': 'forged',
            },
          );

          final query = server.requests.single.query;
          expect(query['action'], 'list');
          expect(query['foo'], 'bar');
          expect(query['request_time'], '1700000000');
          expect(
            query['request_token'],
            BaotaAuth.sign('test-api-key', '1700000000'),
          );
        } finally {
          client.dispose();
          await server.close();
        }
      },
    );
  });

  group('BaotaDockerApi fallback boundaries', () {
    test(
      'falls back to /mod for operations when /btdocker is unsupported',
      () async {
        final server = await _Server.start((request, _, _) async {
          if (request.uri.path.startsWith('/btdocker')) {
            request.response.statusCode = 404;
          } else {
            await _writeJson(request, {'status': true});
          }
        });
        final client = _client(server);
        try {
          await BaotaDockerApi(client).operate(
            const BaotaDockerContainer(id: 'c1', name: 'nginx'),
            'restart',
          );

          expect(server.requests.map((r) => r.path), [
            '/btdocker/container/restart',
            '/mod/docker/com/restart/stype',
          ]);
          expect(server.requests.last.body['id'], 'c1');
          expect(server.requests.last.body['name'], 'nginx');
        } finally {
          client.dispose();
          await server.close();
        }
      },
    );

    test(
      'does not fall back when the first route fails authentication',
      () async {
        final server = await _Server.start((request, _, _) async {
          request.response.statusCode = 401;
          await _writeJson(request, {'error': 'whitelist'});
        });
        final client = _client(server);
        try {
          await expectLater(
            BaotaDockerApi(client).listContainers(),
            throwsA(
              isA<BaotaException>().having(
                (e) => e.kind,
                'kind',
                BaotaFailureKind.auth,
              ),
            ),
          );

          expect(server.requests.map((r) => r.path), [
            '/btdocker/container/get_list',
          ]);
        } finally {
          client.dispose();
          await server.close();
        }
      },
    );
  });

  test('probe reports the panel system as its local node version', () async {
    final server = await _Server.start((request, _, _) async {
      switch (request.uri.queryParameters['action']) {
        case 'GetSystemTotal':
          await _writeJson(request, {
            'system': 'CentOS 8',
            'hostname': 'web-01',
          });
        case 'GetDiskInfo':
          await _writeJson(request, []);
        default:
          await _writeJson(request, {'up': 1, 'down': 2});
      }
    });
    final client = _client(server);
    try {
      final result = await BaotaProbeService.detectClient(client);

      expect(result.isPro, isFalse);
      expect(result.nodeApiAvailable, isFalse);
      expect(result.nodes.single.isLocal, isTrue);
      expect(result.nodes.single.version, 'CentOS 8');
    } finally {
      client.dispose();
      await server.close();
    }
  });
}
