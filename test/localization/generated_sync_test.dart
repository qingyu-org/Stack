import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Set<String> _messageKeys(String path) {
  final json =
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  return json.keys.where((key) => !key.startsWith('@')).toSet();
}

String _generatedSource(String locale) => File(
  'lib/core/localization/generated/app_localizations_$locale.dart',
).readAsStringSync();

/// A generated localization member is either `String get key => ...` for a
/// plain message or `String key(...)` when the message has placeholders.
Set<String> _declaredMembers(String source) {
  final pattern = RegExp(
    r'^\s*String\s+(?:get\s+)?([A-Za-z0-9_]+)',
    multiLine: true,
  );
  return {for (final match in pattern.allMatches(source)) match.group(1)!};
}

void main() {
  test('generated en and zh sources contain every ARB message', () {
    final enKeys = _messageKeys('lib/core/localization/l10n/app_en.arb');
    final zhKeys = _messageKeys('lib/core/localization/l10n/app_zh.arb');

    expect(enKeys, isNotEmpty);
    expect(enKeys, zhKeys);

    for (final locale in ['en', 'zh']) {
      final declared = _declaredMembers(_generatedSource(locale));
      final missing = enKeys.difference(declared);
      expect(
        missing,
        isEmpty,
        reason:
            'generated app_localizations_$locale.dart is missing $missing; '
            'run flutter gen-l10n after editing the ARB files',
      );
    }
  });

  test('Baota and container upgrade strings exist in both languages', () {
    final en =
        jsonDecode(
              File('lib/core/localization/l10n/app_en.arb').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final zh =
        jsonDecode(
              File('lib/core/localization/l10n/app_zh.arb').readAsStringSync(),
            )
            as Map<String, dynamic>;

    const required = {
      'baota_tabOverview',
      'baota_tabSites',
      'baota_tabDatabases',
      'baota_tabContainers',
      'baota_tabCron',
      'baota_apiKeyHint',
      'containers_forcePullImage',
      'containers_forcePullWarning',
      'containers_normalUpdateHint',
      'containers_imagePreviewAffected',
      'containers_targetImageRequired',
      'containers_upgradeDataLossWarning',
    };

    for (final key in required) {
      expect(en[key], isA<String>(), reason: 'en is missing $key');
      expect(
        (en[key] as String).trim(),
        isNotEmpty,
        reason: 'en $key is empty',
      );
      expect(zh[key], isA<String>(), reason: 'zh is missing $key');
      expect(
        (zh[key] as String).trim(),
        isNotEmpty,
        reason: 'zh $key is empty',
      );
    }
  });
}
