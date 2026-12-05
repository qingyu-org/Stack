import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota_api.dart';
import 'package:featherstack/presentation/features/baota/providers/baota_ssl_provider.dart';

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
        case 'GetSSL':
          request.response.write(
            jsonEncode({
              'status': true,
              'oid': 12,
              'key': 'private-key',
              'csr': 'certificate',
              'type': '4',
              'httpTohttps': true,
              'domain': [
                {'name': 'example.com'},
                {'name': 'www.example.com'},
              ],
              'endtime': '1765000000',
              'tls_versions': {
                'TLSv1': false,
                'TLSv1.1': false,
                'TLSv1.2': true,
                'TLSv1.3': true,
              },
            }),
          );
        default:
          request.response.write(jsonEncode({'status': true}));
      }
      await request.response.close();
    });
    client = BaotaClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'ssl-test-key',
      userAgent: 'FeatherStack-Test',
    );
    client.clock = () => DateTime.fromMillisecondsSinceEpoch(1700000000123);
  });

  tearDown(() async {
    client.dispose();
    await server.close(force: true);
  });

  test('deploying a certificate saves it and then enables HTTPS', () async {
    final api = BaotaApi(client);

    await api.deploySiteSsl(
      siteName: 'example.com',
      certificate: '-----BEGIN CERTIFICATE-----\ncert\n',
      privateKey: '-----BEGIN PRIVATE KEY-----\nkey\n',
    );

    expect(requests.map((r) => r.action), ['SetSSL', 'SetSSLConf']);
    expect(requests[0].body['siteName'], 'example.com');
    expect(requests[0].body['csr'], contains('BEGIN CERTIFICATE'));
    expect(requests[0].body['key'], contains('BEGIN PRIVATE KEY'));
    expect(requests[1].body['siteName'], 'example.com');
  });

  test('forced HTTPS redirect uses the documented actions', () async {
    final api = BaotaApi(client);

    await api.setSiteHttpToHttps(siteName: 'example.com', enabled: true);
    await api.setSiteHttpToHttps(siteName: 'example.com', enabled: false);

    expect(requests.map((r) => r.action), ['HttpToHttps', 'CloseToHttps']);
    expect(requests.every((r) => r.body['siteName'] == 'example.com'), isTrue);
  });

  test('snapshot parses certificate status and domains', () async {
    final json = await BaotaApi(client).getSiteSsl('example.com');
    final snapshot = BaotaSiteSslSnapshot.fromJson(json);

    expect(snapshot.enabled, isTrue);
    expect(snapshot.httpToHttps, isTrue);
    expect(snapshot.provider, '自定义证书');
    expect(snapshot.domains, ['example.com', 'www.example.com']);
    expect(snapshot.expireDate, isNotEmpty);
    expect(snapshot.tlsVersions, ['TLSv1.2', 'TLSv1.3']);
  });

  test('snapshot keeps a disabled site disabled', () {
    final snapshot = BaotaSiteSslSnapshot.fromJson({
      'status': false,
      'key': false,
      'csr': false,
      'httpTohttps': false,
      'domain': [
        {'name': 'example.com'},
      ],
    });

    expect(snapshot.enabled, isFalse);
    expect(snapshot.httpToHttps, isFalse);
    expect(snapshot.provider, isEmpty);
    expect(snapshot.expireDate, isEmpty);
  });
}
