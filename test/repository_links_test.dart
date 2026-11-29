import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('Repository links', () {
    test('both READMEs link to the current repository and policies', () {
      for (final path in ['README.md', 'README.zh-CN.md']) {
        final doc = _read(path);
        expect(
          doc,
          contains('https://github.com/qingyu-org/Stack'),
          reason: '$path must point at the current repository',
        );
        expect(
          doc,
          contains('https://github.com/qingyu-org/Stack/blob/main/PRIVACY.md'),
          reason: '$path must link the current privacy policy',
        );
        expect(
          doc,
          contains('https://github.com/qingyu-org/Stack/blob/main/TERMS.md'),
          reason: '$path must link the current terms of use',
        );
        expect(
          doc,
          isNot(contains('willow-god/Mono-Dash')),
          reason: '$path must not advertise a stale fork as the source',
        );
      }
    });

    test('both READMEs keep the brand and describe 1Panel and Baota', () {
      final en = _read('README.md');
      final zh = _read('README.zh-CN.md');

      expect(en, contains('FeatherStack'));
      expect(zh, contains('清羽运维栈'));
      expect(zh, contains('羽栈'));
      expect(en, contains('1Panel'));
      expect(zh, contains('1Panel'));
      expect(en, contains('Baota'));
      expect(zh, contains('宝塔'));
    });

    test(
      'the historical upstream URL is only kept as acknowledged history',
      () {
        const upstream = 'nowubh/Mono-Dash';
        final hits = <(String, String)>[
          for (final path in ['README.md', 'README.zh-CN.md'])
            for (final line in _read(path).split('\n'))
              if (line.contains(upstream)) (path, line),
        ];

        expect(hits, isNotEmpty, reason: 'upstream credit should be kept');
        for (final (path, line) in hits) {
          final normalized = line.toLowerCase();
          expect(
            normalized.contains('historical upstream') ||
                line.contains('历史上游') ||
                line.contains('致谢') ||
                normalized.contains('upstream'),
            isTrue,
            reason:
                '$path mentions $upstream without marking it as history: $line',
          );
        }
      },
    );

    test('privacy and terms documents point at the current issue tracker', () {
      for (final path in [
        'PRIVACY.md',
        'PRIVACY.zh-CN.md',
        'TERMS.md',
        'TERMS.zh-CN.md',
      ]) {
        final doc = _read(path);
        expect(
          doc,
          contains('https://github.com/qingyu-org/Stack'),
          reason: '$path must reference the current repository',
        );
        expect(
          doc,
          isNot(contains('nowubh/Mono-Dash')),
          reason: '$path must not reference the old fork',
        );
      }
    });

    test('in-app settings links use the current repository', () {
      final source = _read(
        'lib/presentation/features/servers/screens/servers_settings_tab.dart',
      );

      expect(
        source,
        contains("_repositoryUrl = 'https://github.com/qingyu-org/Stack'"),
      );
      expect(
        source,
        contains(
          "_issueTrackerUrl = 'https://github.com/qingyu-org/Stack/issues'",
        ),
      );
      expect(
        source,
        contains("'https://github.com/qingyu-org/Stack/blob/main/PRIVACY.md'"),
      );
      expect(
        source,
        contains("'https://github.com/qingyu-org/Stack/blob/main/TERMS.md'"),
      );
    });
  });
}
