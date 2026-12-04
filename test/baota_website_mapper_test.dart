import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/baota/baota_website_mapper.dart';

void main() {
  group('BaotaWebsiteMapper', () {
    test('maps a running static site', () {
      final website = BaotaWebsiteMapper.toWebsite({
        'id': 2,
        'name': 'featherstack-dev.example.com',
        'path': '/www/wwwroot/featherstack-dev.example.com',
        'status': '1',
        'ps': 'FeatherStackTest',
        'addtime': '2026-11-30 23:32:01',
        'edate': '0000-00-00',
        'project_type': 'PHP',
        'ssl': -1,
        'php_version': '静态',
      });

      expect(website.id, 2);
      expect(website.primaryDomain, 'featherstack-dev.example.com');
      expect(website.status, 'Running');
      expect(website.type, 'static');
      expect(website.protocol, 'http');
      expect(website.remark, 'FeatherStackTest');
      expect(website.sitePath, '/www/wwwroot/featherstack-dev.example.com');
      expect(website.createdAt, '2026-11-30T23:32:01');
      expect(website.expireDate, '');
      expect(website.runtimeName, '静态');
    });

    test('maps PHP sites to deployment runtime', () {
      final website = BaotaWebsiteMapper.toWebsite({
        'id': 5,
        'name': 'php.example.com',
        'path': '/www/wwwroot/php.example.com',
        'status': '0',
        'project_type': 'PHP',
        'ssl': 1,
        'php_version': '82',
      });

      expect(website.status, 'Stopped');
      expect(website.type, 'deployment');
      expect(website.websiteRuntimeType, 'php');
      expect(website.runtimeName, 'PHP 82');
      expect(website.protocol, 'https');
    });

    test('keeps unknown status text instead of guessing', () {
      final website = BaotaWebsiteMapper.toWebsite({
        'id': 9,
        'name': 'odd.example.com',
        'status': 'maintenance',
      });

      expect(website.status, 'maintenance');
    });

    test('maps details, domains and a disabled certificate', () {
      final website = BaotaWebsiteMapper.toWebsite({
        'id': 2,
        'name': 'featherstack-dev.example.com',
        'path': '/www/wwwroot/featherstack-dev.example.com',
        'status': '1',
        'ssl': -1,
        'php_version': '静态',
      });
      final detail = BaotaWebsiteMapper.toDetail(
        website,
        domainsJson: {
          'domains': [
            {
              'id': 'example.com',
              'name': 'featherstack-dev.example.com',
              'binding': false,
              'apply_ssl': 1,
            },
          ],
        },
        sslJson: {'status': false, 'oid': -1, 'key': false},
        logBasePath: '/www/wwwlogs',
      );

      expect(detail.domains, hasLength(1));
      expect(detail.domains.first.domain, 'featherstack-dev.example.com');
      expect(
        detail.domains.first.id,
        BaotaWebsiteMapper.domainKey('featherstack-dev.example.com'),
      );
      expect(detail.ssl, isNull);
      expect(
        detail.accessLogPath,
        '/www/wwwlogs/featherstack-dev.example.com.log',
      );
      expect(
        detail.errorLogPath,
        '/www/wwwlogs/featherstack-dev.example.com.error.log',
      );
    });

    test('maps an enabled certificate', () {
      final ssl = BaotaWebsiteMapper.sslFromJson({
        'status': true,
        'oid': 12,
        'key': true,
        'type': '1',
        'domain': [
          {'name': 'example.com'},
        ],
        'endtime': 1767225600,
      });

      expect(ssl, isNotNull);
      expect(ssl!.id, 12);
      expect(ssl.primaryDomain, 'example.com');
      expect(ssl.provider, "Let's Encrypt");
      expect(ssl.expireDate, isNotEmpty);
    });

    test('splits log bodies into lines', () {
      expect(BaotaWebsiteMapper.logLines({'data': 'a\nb\r\n\nc'}), [
        'a',
        'b',
        'c',
      ]);
      expect(BaotaWebsiteMapper.logLines({}), isEmpty);
      expect(
        BaotaWebsiteMapper.logPathFrom({'path': '/www/wwwlogs'}),
        '/www/wwwlogs',
      );
    });
  });
}
