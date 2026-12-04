@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota_api.dart';
import 'package:featherstack/data/dto/website/website_create_req.dart';
import 'package:featherstack/data/dto/website/website_domain_req.dart';
import 'package:featherstack/data/dto/website/website_search_req.dart';
import 'package:featherstack/data/repositories_impl/baota_dashboard_repository_impl.dart';
import 'package:featherstack/data/repositories_impl/baota_website_repository_impl.dart';
import 'package:featherstack/data/services/baota_probe_service.dart';

/// 真实宝塔面板冒烟测试。
///
/// 默认跳过；设置以下环境变量后运行：
///   BAOTA_LIVE=1 BAOTA_HOST=<面板地址> BAOTA_PORT=<端口> \
///   BAOTA_API_KEY=<接口密钥> flutter test --tags live test/baota_live_probe_test.dart
///
/// 只创建一个临时静态站点并在结束时删除，不修改已有站点。
void main() {
  final live = Platform.environment['BAOTA_LIVE'] == '1';
  final apiKey = Platform.environment['BAOTA_API_KEY'] ?? '';
  final host = Platform.environment['BAOTA_HOST'] ?? '';
  final port = int.tryParse(Platform.environment['BAOTA_PORT'] ?? '') ?? 0;

  group('Baota live panel', () {
    late BaotaClient client;
    late BaotaApi api;

    setUpAll(() {
      if (!live) return;
      expect(host, isNotEmpty, reason: 'BAOTA_HOST is required for live tests');
      expect(
        port,
        greaterThan(0),
        reason: 'BAOTA_PORT is required for live tests',
      );
      client = BaotaClient(
        baseUrl: 'http://$host:$port',
        apiKey: apiKey,
        userAgent: 'FeatherStack-live-test',
      );
      api = BaotaApi(client);
    });

    tearDownAll(() {
      if (live) client.dispose();
    });

    test('probes version and edition', () async {
      if (!live) return;
      final result = await BaotaProbeService.detect(api);
      expect(result.panelProductName, '宝塔面板');
      expect(result.panelVersion, isNotEmpty);
      printOnFailure(
        'panel=${result.panelVersion} edition=${result.edition} '
        'note=${result.editionNote}',
      );
    });

    test('loads dashboard metrics', () async {
      if (!live) return;
      final repo = BaotaDashboardRepository(api, host: host);
      final dashboard = await repo.getDashboard(
        ioOption: 'all',
        netOption: 'all',
      );
      expect(dashboard.current.memoryTotal, greaterThan(0));
      expect(dashboard.base.cpuLogicalCores, greaterThan(0));
      expect(dashboard.current.disks, isNotEmpty);
      expect(dashboard.base.hostname, isNotEmpty);
    });

    test('lists and round-trips a temporary static site', () async {
      if (!live) return;
      final repo = BaotaWebsiteRepository(api);
      final before = await repo.searchWebsites(
        const WebsiteSearchReq(page: 1, pageSize: 100),
      );
      final domain =
          'featherstack-live-${DateTime.now().millisecondsSinceEpoch}.example.com';

      var createdId = 0;
      try {
        await repo.createWebsite(
          WebsiteCreateReq(
            alias: domain,
            type: 'static',
            domains: [WebsiteDomainReq(domain: domain, port: 80)],
          ),
        );
        final after = await repo.searchWebsites(
          const WebsiteSearchReq(page: 1, pageSize: 100),
        );
        final created = after.items.where(
          (item) => item.primaryDomain == domain,
        );
        expect(created, isNotEmpty, reason: 'created site should be listed');
        createdId = created.first.id;
        expect(created.first.type, 'static');
        expect(created.first.status, 'Running');

        await repo.operateWebsite(createdId, 'stop');
        final stopped = await repo.searchWebsites(
          const WebsiteSearchReq(page: 1, pageSize: 100),
        );
        expect(
          stopped.items.firstWhere((item) => item.id == createdId).status,
          'Stopped',
        );
        await repo.operateWebsite(createdId, 'start');

        final detail = await repo.getWebsite(createdId);
        expect(detail.website.primaryDomain, domain);
        expect(detail.domains, isNotEmpty);
      } finally {
        if (createdId != 0) {
          await repo.deleteWebsite(createdId);
          final remaining = await repo.searchWebsites(
            const WebsiteSearchReq(page: 1, pageSize: 100),
          );
          expect(
            remaining.items.any((item) => item.id == createdId),
            isFalse,
            reason: 'temporary site should be deleted',
          );
        } else {
          expect(before.total, greaterThanOrEqualTo(0));
        }
      }
    });
  });
}
