import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_auth.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/core/network/dio_client.dart';
import 'package:featherstack/data/api/dashboard_api.dart';
import 'package:featherstack/data/services/baota_probe_service.dart';

class _RequestRecord {
  _RequestRecord(this.method, this.path, this.query, this.body);

  final String method;
  final String path;
  final Map<String, String> query;
  final Map<String, String> body;

  String get action => query['action'] ?? '';
}

class _BaotaMock {
  _BaotaMock(this.server, this.apiKey);

  final HttpServer server;
  final String apiKey;
  final List<_RequestRecord> requests = [];
  int badTokenStatus = -1;

  static Future<_BaotaMock> start({String apiKey = 'test-api-key'}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final mock = _BaotaMock(server, apiKey);
    unawaited(mock._listen());
    return mock;
  }

  String get baseUrl => 'http://127.0.0.1:${server.port}';

  Future<void> _listen() async {
    await for (final request in server) {
      final bodyText = await utf8.decoder.bind(request).join();
      final body = bodyText.isEmpty
          ? <String, String>{}
          : Uri.splitQueryString(bodyText);
      final record = _RequestRecord(
        request.method,
        request.uri.path,
        request.uri.queryParameters,
        body,
      );
      requests.add(record);
      request.response.headers.contentType = ContentType.json;

      final expected = BaotaAuth.sign(apiKey, body['request_time'] ?? '');
      if (badTokenStatus >= 0) {
        request.response.statusCode = badTokenStatus;
        if (badTokenStatus == 200) {
          request.response.write(
            jsonEncode({'status': false, 'msg': 'IP白名单校验失败'}),
          );
        } else {
          request.response.write(jsonEncode({'error': 'whitelist'}));
        }
        await request.response.close();
        continue;
      }

      if (body['request_token'] != expected) {
        request.response.write(
          jsonEncode({'status': false, 'msg': 'request_token 无效'}),
        );
        await request.response.close();
        continue;
      }

      switch (record.path) {
        case '/system':
          if (record.action == 'GetSystemTotal') {
            request.response.write(
              jsonEncode({
                'system': 'CentOS 8',
                'hostname': 'web-01',
                'cpuRealUsed': 12.5,
                'cpuNum': 4,
                'memTotal': 4096,
                'memRealUsed': 1024,
                'memFree': 3072,
                'time': '10 days',
                'load': [0.1, 0.2, 0.3],
              }),
            );
          } else if (record.action == 'GetDiskInfo') {
            request.response.write(
              jsonEncode([
                {
                  'path': '/',
                  'size': ['100', '0'],
                  'used': ['40', '0'],
                  'avail': ['60', '0'],
                  'use': '40',
                },
              ]),
            );
          } else if (record.action == 'GetNetWork') {
            request.response.write(jsonEncode({'up': 2048, 'down': 4096}));
          } else {
            request.response.statusCode = 404;
          }
          break;
        case '/site':
          request.response.write(
            jsonEncode({
              'data': [
                {'id': 1, 'name': 'example.com', 'status': '1'},
              ],
            }),
          );
          break;
        default:
          request.response.statusCode = 404;
      }
      await request.response.close();
    }
  }

  Future<void> close() async {
    await server.close(force: true);
  }
}

BaotaClient _client(_BaotaMock mock, {String apiKey = 'test-api-key'}) {
  final client = BaotaClient(
    baseUrl: mock.baseUrl,
    apiKey: apiKey,
    userAgent: 'FeatherStack-Test',
    requestTimeout: const Duration(seconds: 2),
  );
  client.clock = () => DateTime.fromMillisecondsSinceEpoch(1700000000123);
  return client;
}

void main() {
  group('Baota connection probe', () {
    test('signs POST form fields and reads the system overview', () async {
      final mock = await _BaotaMock.start();
      final client = _client(mock);
      try {
        final result = await BaotaProbeService.detectClient(client);

        expect(result.isPro, isFalse);
        expect(result.nodes.single.isLocal, isTrue);
        expect(mock.requests, isNotEmpty);
        expect(
          mock.requests.map((request) => request.path),
          contains('/system'),
        );
        for (final request in mock.requests.where((r) => r.path == '/system')) {
          expect(request.method, 'POST');
          expect(request.query['action'], isNotNull);
          expect(request.body['request_time'], '1700000000');
          expect(
            request.body['request_token'],
            BaotaAuth.sign('test-api-key', '1700000000'),
          );
        }
      } finally {
        client.dispose();
        await mock.close();
      }
    });

    test('maps an allowlist or token rejection to an auth failure', () async {
      final mock = await _BaotaMock.start();
      mock.badTokenStatus = 200;
      final client = _client(mock);
      try {
        await expectLater(
          BaotaProbeService.detectClient(client),
          throwsA(
            isA<BaotaException>()
                .having((e) => e.kind, 'kind', BaotaFailureKind.auth)
                .having((e) => e.message, 'message', contains('白名单')),
          ),
        );
      } finally {
        client.dispose();
        await mock.close();
      }
    });

    test('maps HTTP 401 and 403 to auth failures', () async {
      final mock = await _BaotaMock.start();
      mock.badTokenStatus = 401;
      final client = _client(mock);
      try {
        await expectLater(
          BaotaProbeService.detectClient(client),
          throwsA(
            isA<BaotaException>().having(
              (e) => e.kind,
              'kind',
              BaotaFailureKind.auth,
            ),
          ),
        );
      } finally {
        client.dispose();
        await mock.close();
      }
    });

    test('maps a timeout to a network failure', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final subscription = server.listen((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await request.response.close();
      });
      final client = BaotaClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        apiKey: 'test-api-key',
        userAgent: 'FeatherStack-Test',
        requestTimeout: const Duration(milliseconds: 50),
      );
      try {
        await expectLater(
          BaotaProbeService.detectClient(client),
          throwsA(
            isA<BaotaException>().having(
              (e) => e.kind,
              'kind',
              BaotaFailureKind.network,
            ),
          ),
        );
      } finally {
        client.dispose();
        await subscription.cancel();
        await server.close(force: true);
      }
    });

    test('maps a certificate failure to a TLS failure', () async {
      final client = BaotaClient(
        baseUrl: 'https://127.0.0.1:1',
        apiKey: 'test-api-key',
        userAgent: 'FeatherStack-Test',
      );
      client.raw.httpClientAdapter = _BadCertificateAdapter();
      try {
        await expectLater(
          BaotaProbeService.detectClient(client),
          throwsA(
            isA<BaotaException>().having(
              (e) => e.kind,
              'kind',
              BaotaFailureKind.tls,
            ),
          ),
        );
      } finally {
        client.dispose();
      }
    });

    test('maps malformed JSON to a response failure', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final subscription = server.listen((request) async {
        await utf8.decoder.bind(request).join();
        request.response.write('<html>not json</html>');
        await request.response.close();
      });
      final client = BaotaClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        apiKey: 'test-api-key',
        userAgent: 'FeatherStack-Test',
      );
      try {
        await expectLater(
          BaotaProbeService.detectClient(client),
          throwsA(
            isA<BaotaException>().having(
              (e) => e.kind,
              'kind',
              BaotaFailureKind.response,
            ),
          ),
        );
      } finally {
        client.dispose();
        await subscription.cancel();
        await server.close(force: true);
      }
    });

    test('maps HTTP 404 to unsupported', () async {
      final mock = await _BaotaMock.start();
      mock.badTokenStatus = 404;
      final client = _client(mock);
      try {
        await expectLater(
          BaotaProbeService.detectClient(client),
          throwsA(
            isA<BaotaException>().having(
              (e) => e.kind,
              'kind',
              BaotaFailureKind.unsupported,
            ),
          ),
        );
      } finally {
        client.dispose();
        await mock.close();
      }
    });
  });

  test('1Panel probing still uses the /api/v2 dashboard route', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <String>[];
    final listener = server.listen((request) async {
      requests.add('${request.method} ${request.uri.path}');
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'code': 200,
          'data': {
            'platform': 'linux',
            'platformVersion': 'centos',
            'kernelArch': 'x86_64',
            'kernelVersion': '5.10',
          },
        }),
      );
      await request.response.close();
    });
    final client = DioClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'test-key',
      userAgent: 'FeatherStack-Test',
    );
    try {
      await DashboardApi(client).getOsInfo();
      expect(requests, ['GET /api/v2/dashboard/base/os']);
    } finally {
      client.dispose();
      await listener.cancel();
      await server.close(force: true);
    }
  });
}

class _BadCertificateAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.badCertificate,
      message: 'self signed',
    );
  }

  @override
  void close({bool force = false}) {}
}
