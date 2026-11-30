import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mono_dash/core/network/baota_auth.dart';

void main() {
  group('BaotaAuth', () {
    test('signs md5(request_time + md5(api_key))', () {
      const apiKey = 'test-key';
      final keyHash = md5.convert(utf8.encode(apiKey)).toString();
      final expected = md5
          .convert(utf8.encode('1700000000$keyHash'))
          .toString();

      expect(BaotaAuth.sign(apiKey, '1700000000'), expected);
    });

    test('parameters use second-level request_time', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1700000000123);
      final params = BaotaAuth.parameters('secret', now: now);

      expect(params['request_time'], '1700000000');
      expect(
        params['request_token'],
        BaotaAuth.sign('secret', '1700000000'),
      );
    });

    test('different keys produce different tokens', () {
      expect(
        BaotaAuth.sign('key-a', '1700000000'),
        isNot(BaotaAuth.sign('key-b', '1700000000')),
      );
    });
  });
}
