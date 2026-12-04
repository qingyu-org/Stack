import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_auth.dart';

void main() {
  group('BaotaAuth', () {
    test('matches the official double-MD5 vector', () {
      // Fixed vector: md5('1700000000' + md5('test-api-key')).
      expect(
        BaotaAuth.sign('test-api-key', '1700000000'),
        'a12db6832938c8cdcec9513fb29c3277',
      );
    });

    test('signs md5(request_time + md5(api_key))', () {
      const apiKey = 'test-key';
      final keyHash = md5.convert(utf8.encode(apiKey)).toString();
      final expected = md5
          .convert(utf8.encode('1700000000$keyHash'))
          .toString();

      expect(BaotaAuth.sign(apiKey, '1700000000'), expected);
    });

    test('produces a 32 character lowercase hex token', () {
      final token = BaotaAuth.sign('another-key', '1700000001');
      expect(token, hasLength(32));
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(token), isTrue);
    });

    test('changes when the timestamp or API key changes', () {
      final baseline = BaotaAuth.sign('key', '1700000000');
      expect(BaotaAuth.sign('key', '1700000001'), isNot(baseline));
      expect(BaotaAuth.sign('other-key', '1700000000'), isNot(baseline));
    });

    test('uses a seconds-precision clock and never exposes the API key', () {
      final fields = BaotaAuth.signedFields(
        'super-secret-key',
        now: DateTime.fromMillisecondsSinceEpoch(1700000000123),
      );

      expect(fields['request_time'], '1700000000');
      expect(
        fields['request_token'],
        BaotaAuth.sign('super-secret-key', '1700000000'),
      );
      expect(fields.values, isNot(contains('super-secret-key')));
      expect(fields.keys, containsAll(['request_time', 'request_token']));
    });

    test('parameters use second-level request_time', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1700000000123);
      final params = BaotaAuth.parameters('secret', now: now);

      expect(params['request_time'], '1700000000');
      expect(params['request_token'], BaotaAuth.sign('secret', '1700000000'));
    });

    test('keeps empty keys deterministic but distinct from real keys', () {
      final empty = BaotaAuth.sign('', '1700000000');
      expect(empty, hasLength(32));
      expect(empty, isNot(BaotaAuth.sign('key', '1700000000')));
    });
  });
}
