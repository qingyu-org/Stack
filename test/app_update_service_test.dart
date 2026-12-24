import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/services/app_update_service.dart';

void main() {
  group('AppVersion', () {
    test('parses tags and ignores build metadata', () {
      final beta = AppVersion.tryParse('v1.3.0-beta.10+42');
      expect(beta, isNotNull);
      expect(beta!.core, '1.3.0');
      expect(beta.prerelease, ['beta', '10']);
      expect(beta.full, '1.3.0-beta.10');

      expect(AppVersion.tryParse('1.3')!.full, '1.3.0');
      expect(AppVersion.tryParse('nightly'), isNull);
    });

    test('orders pre-release identifiers numerically', () {
      final beta9 = AppVersion.tryParse('1.3.0-beta.9')!;
      final beta10 = AppVersion.tryParse('1.3.0-beta.10')!;
      expect(beta10.compareTo(beta9), greaterThan(0));
      expect(beta9.compareTo(beta10), lessThan(0));
    });

    test('stable outranks the same pre-release version', () {
      final stable = AppVersion.tryParse('1.3.0')!;
      final beta = AppVersion.tryParse('1.3.0-beta.10')!;
      expect(stable.compareTo(beta), greaterThan(0));
      expect(beta.compareTo(stable), lessThan(0));
    });

    test('next pre-release outranks the previous stable', () {
      final nextBeta = AppVersion.tryParse('1.3.1-beta.1')!;
      final stable = AppVersion.tryParse('1.3.0')!;
      expect(nextBeta.compareTo(stable), greaterThan(0));
    });
  });

  group('selectAndroidUpdateAsset', () {
    const arm64 = AppUpdateAsset(
      name: 'FeatherStack-v1.3.0-beta.14-arm64-v8a.apk',
      downloadUrl: 'https://example.com/stack-arm64.apk',
      size: 100,
    );
    const universal = AppUpdateAsset(
      name: 'FeatherStack-v1.3.0-beta.14-universal.apk',
      downloadUrl: 'https://example.com/stack-universal.apk',
      size: 200,
    );
    const aab = AppUpdateAsset(
      name: 'FeatherStack-v1.3.0-beta.14.aab',
      downloadUrl: 'https://example.com/stack.aab',
      size: 300,
    );

    test('matches ABI aliases and falls back to universal', () {
      expect(
        selectAndroidUpdateAsset([arm64, universal], abi: 'aarch64'),
        arm64,
      );
      expect(
        selectAndroidUpdateAsset([arm64, universal], abi: 'arm64-v8a'),
        arm64,
      );
      expect(
        selectAndroidUpdateAsset([arm64, universal], abi: 'x86_64'),
        universal,
      );
    });

    test('ignores non-APK assets and unsafe URLs', () {
      expect(selectAndroidUpdateAsset([aab], abi: 'arm64-v8a'), isNull);
      const unsafe = AppUpdateAsset(
        name: 'FeatherStack-update.apk',
        downloadUrl: 'file:///tmp/update.apk',
        size: 100,
      );
      expect(selectAndroidUpdateAsset([unsafe]), isNull);
      expect(selectAndroidUpdateAsset([arm64]), arm64);
    });
  });

  group('AppUpdateService', () {
    late HttpServer server;
    late AppUpdateService service;
    late List<String> paths;
    late bool failApi;
    late List<Map<String, dynamic>> releases;

    setUp(() async {
      paths = [];
      failApi = false;
      releases = [
        {
          'tag_name': 'v1.3.0-beta.11',
          'name': 'FeatherStack v1.3.0-beta.11',
          'body': 'beta notes',
          'html_url':
              'https://github.com/qingyu-org/Stack/releases/tag/v1.3.0-beta.11',
          'prerelease': true,
          'draft': false,
          'published_at': '2026-12-04T10:00:00Z',
          'assets': [
            {
              'name': 'FeatherStack-v1.3.0-beta.11-arm64-v8a.apk',
              'browser_download_url':
                  'https://github.com/qingyu-org/Stack/releases/download/v1.3.0-beta.11/arm64.apk',
              'size': 1200,
              'content_type': 'application/vnd.android.package-archive',
            },
            {
              'name': 'FeatherStack-v1.3.0-beta.11-universal.apk',
              'browser_download_url':
                  'https://github.com/qingyu-org/Stack/releases/download/v1.3.0-beta.11/universal.apk',
              'size': 2400,
              'content_type': 'application/vnd.android.package-archive',
            },
            {
              'name': 'FeatherStack-v1.3.0-beta.11.aab',
              'browser_download_url':
                  'https://github.com/qingyu-org/Stack/releases/download/v1.3.0-beta.11/app.aab',
              'size': 3600,
              'content_type': 'application/octet-stream',
            },
          ],
        },
        {
          'tag_name': 'v1.3.0-beta.10',
          'name': 'FeatherStack v1.3.0-beta.10',
          'body': 'current',
          'html_url':
              'https://github.com/qingyu-org/Stack/releases/tag/v1.3.0-beta.10',
          'prerelease': true,
          'draft': false,
          'published_at': '2026-12-03T10:00:00Z',
        },
        {
          'tag_name': 'v1.2.9',
          'name': 'FeatherStack v1.2.9',
          'body': 'old',
          'html_url': 'https://github.com/qingyu-org/Stack/releases/tag/v1.2.9',
          'prerelease': false,
          'draft': false,
          'published_at': '2026-11-01T10:00:00Z',
        },
        {
          'tag_name': 'v1.4.0',
          'name': 'draft',
          'body': 'draft',
          'html_url': 'https://github.com/qingyu-org/Stack/releases/tag/v1.4.0',
          'prerelease': false,
          'draft': true,
          'published_at': '2026-12-05T10:00:00Z',
        },
      ];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        paths.add(request.uri.path);
        if (request.uri.path == '/repos/qingyu-org/Stack/releases') {
          if (failApi) {
            request.response.statusCode = 403;
            request.response.headers.contentType = ContentType.json;
            request.response.write(jsonEncode({'message': 'rate limited'}));
          } else {
            request.response.headers.contentType = ContentType.json;
            request.response.write(jsonEncode(releases));
          }
        } else if (request.uri.path == '/releases.atom') {
          request.response.headers.contentType = ContentType(
            'application',
            'atom+xml',
            charset: 'utf-8',
          );
          request.response.write(_atom);
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });
      service = AppUpdateService(
        apiBaseUrl: 'http://127.0.0.1:${server.port}',
        atomUrl: 'http://127.0.0.1:${server.port}/releases.atom',
      );
    });

    tearDown(() async {
      service.dispose();
      await server.close(force: true);
    });

    test('picks the highest pre-release above the current version', () async {
      final update = await service.checkForUpdate(
        currentVersion: '1.3.0-beta.10',
      );

      expect(update, isNotNull);
      expect(update!.version.full, '1.3.0-beta.11');
      expect(update.prerelease, isTrue);
      expect(update.notes, 'beta notes');
      expect(update.assets, hasLength(3));
      expect(
        selectAndroidUpdateAsset(update.assets, abi: 'arm64-v8a')!.name,
        'FeatherStack-v1.3.0-beta.11-arm64-v8a.apk',
      );
      expect(
        selectAndroidUpdateAsset(update.assets, abi: 'armeabi-v7a')!.name,
        'FeatherStack-v1.3.0-beta.11-universal.apk',
      );
      expect(
        selectAndroidUpdateAsset(update.assets)!.name,
        'FeatherStack-v1.3.0-beta.11-universal.apk',
      );
      expect(paths, ['/repos/qingyu-org/Stack/releases']);
    });

    test('skips pre-releases when they are disabled', () async {
      final update = await service.checkForUpdate(
        currentVersion: '1.3.0-beta.10',
        includePrereleases: false,
      );

      expect(update, isNull);
    });

    test('returns null when the current version is the newest', () async {
      final update = await service.checkForUpdate(currentVersion: '1.4.0');

      expect(update, isNull);
    });

    test('falls back to the releases atom feed when the API fails', () async {
      failApi = true;
      final update = await service.checkForUpdate(
        currentVersion: '1.3.0-beta.10',
      );

      expect(update, isNotNull);
      expect(update!.version.full, '1.3.0-beta.12');
      expect(update.prerelease, isTrue);
      expect(update.notes, 'atom notes');
      expect(paths, ['/repos/qingyu-org/Stack/releases', '/releases.atom']);
    });
  });
}

const _atom = '''
<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <entry>
    <id>tag:github.com,2008:Repository/1/v1.3.0-beta.12</id>
    <link rel="alternate" type="text/html" href="https://github.com/qingyu-org/Stack/releases/tag/v1.3.0-beta.12"/>
    <title>FeatherStack v1.3.0-beta.12</title>
    <updated>2026-12-04T11:00:00Z</updated>
    <content type="html">&lt;p&gt;atom notes&lt;/p&gt;</content>
  </entry>
  <entry>
    <id>tag:github.com,2008:Repository/1/v1.3.0-beta.11</id>
    <link rel="alternate" type="text/html" href="https://github.com/qingyu-org/Stack/releases/tag/v1.3.0-beta.11"/>
    <title>FeatherStack v1.3.0-beta.11</title>
    <updated>2026-12-04T10:00:00Z</updated>
    <content type="html">&lt;p&gt;older&lt;/p&gt;</content>
  </entry>
</feed>
''';
