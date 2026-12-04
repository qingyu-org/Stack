import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/app_user_agent.dart';

void main() {
  test('sanitizes localized and quoted OS version for HTTP headers', () {
    final value = AppUserAgent.commentValue(
      '"Windows 11 家庭版 中文版" 10.0 Build 26300',
    );

    expect(value, 'Windows 11 10.0 Build 26300');
    expect(RegExp(r'^[\x20-\x7E]+$').hasMatch(value), isTrue);
  });

  test('keeps a printable ASCII OS version unchanged', () {
    expect(
      AppUserAgent.commentValue('Android 15 (API 35)'),
      'Android 15 API 35',
    );
  });
}
