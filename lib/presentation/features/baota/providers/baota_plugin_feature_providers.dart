import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/baota_client_provider.dart';
import '../../../../data/api/baota/baota_fail2ban_api.dart';
import '../../../../data/api/baota/baota_syssafe_api.dart';
import '../../../../data/api/baota/baota_tamper_api.dart';
import '../../../../data/api/baota/baota_total_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_fail2ban_dtos.dart';
import '../../../../data/dto/baota/baota_syssafe_dtos.dart';
import '../../../../data/dto/baota/baota_tamper_dtos.dart';
import '../../../../data/dto/baota/baota_total_dtos.dart';

Future<BaotaApi> _baotaApi(Ref ref, int serverId) async {
  final client = await ref.watch(baotaClientProvider(serverId).future);
  return BaotaApi(client);
}

/// 网站监控报表：站点列表 + 全局开关。
final baotaTotalOverviewProvider = FutureProvider.autoDispose
    .family<BaotaTotalOverview, int>((ref, serverId) async {
      final api = BaotaTotalApi(await _baotaApi(ref, serverId));
      return api.getOverview();
    });

class BaotaTotalSiteDetail {
  const BaotaTotalSiteDetail({
    required this.summary,
    required this.traffic,
    required this.spiders,
    required this.regions,
  });

  final BaotaTotalSiteSummary summary;
  final BaotaTotalTraffic traffic;
  final BaotaTotalSpiderReport spiders;
  final List<BaotaTotalRegion> regions;
}

/// 网站监控报表：单站点日报/流量/蜘蛛/地区。
final baotaTotalSiteDetailProvider = FutureProvider.autoDispose
    .family<BaotaTotalSiteDetail, ({int serverId, String siteName, String day})>(
      (ref, key) async {
        final api = BaotaTotalApi(await _baotaApi(ref, key.serverId));
        final summary = await api.getSiteSummary(
          key.siteName,
          today: key.day.isEmpty ? null : key.day,
        );
        final results = await Future.wait([
          api.getSiteTraffic(key.siteName),
          api.getSiteSpiders(key.siteName),
          api.getSiteRegions(
            key.siteName,
            day: key.day.isEmpty ? null : key.day,
          ),
        ]);
        return BaotaTotalSiteDetail(
          summary: summary,
          traffic: results[0] as BaotaTotalTraffic,
          spiders: results[1] as BaotaTotalSpiderReport,
          regions: results[2] as List<BaotaTotalRegion>,
        );
      },
    );

/// 网站防篡改：服务状态 + 站点列表。
final baotaTamperOverviewProvider = FutureProvider.autoDispose
    .family<BaotaTamperOverview, int>((ref, serverId) async {
      final api = BaotaTamperApi(await _baotaApi(ref, serverId));
      return api.getOverview();
    });

/// 网站防篡改：单站点日志（按日期）。
final baotaTamperLogsProvider = FutureProvider.autoDispose
    .family<BaotaTamperSiteLogs, ({int serverId, String siteName, String day})>(
      (ref, key) async {
        final api = BaotaTamperApi(await _baotaApi(ref, key.serverId));
        return api.getSiteLogs(
          key.siteName,
          day: key.day.isEmpty ? null : key.day,
        );
      },
    );

/// 网站防篡改：操作日志。
final baotaTamperOperationLogsProvider = FutureProvider.autoDispose
    .family<List<BaotaTamperOperationLog>, int>((ref, serverId) async {
      final api = BaotaTamperApi(await _baotaApi(ref, serverId));
      return api.getOperationLogs();
    });

/// 系统加固：总开关 + 加固项列表。
final baotaSysSafeStatusProvider = FutureProvider.autoDispose
    .family<BaotaSysSafeStatus, int>((ref, serverId) async {
      final api = BaotaSysSafeApi(await _baotaApi(ref, serverId));
      return api.getStatus();
    });

/// 系统加固：某一加固项的受保护路径配置。
final baotaSysSafeConfigProvider = FutureProvider.autoDispose
    .family<BaotaSysSafeConfig, ({int serverId, String key})>(
      (ref, key) async {
        final api = BaotaSysSafeApi(await _baotaApi(ref, key.serverId));
        return api.getSafeConfig(key.key);
      },
    );

/// 系统加固：SSH 加固策略。
final baotaSysSafeSshConfigProvider = FutureProvider.autoDispose
    .family<BaotaSysSshConfig, int>((ref, serverId) async {
      final api = BaotaSysSafeApi(await _baotaApi(ref, serverId));
      return api.getSshConfig();
    });

/// 系统加固：异常进程白名单。
final baotaSysSafeProcessWhiteProvider = FutureProvider.autoDispose
    .family<List<String>, int>((ref, serverId) async {
      final api = BaotaSysSafeApi(await _baotaApi(ref, serverId));
      return api.getProcessWhitelist();
    });

/// 系统加固：SSH 封锁 IP 列表。
final baotaSysSafeBlockedIpsProvider = FutureProvider.autoDispose
    .family<List<BaotaSysSshLimit>, int>((ref, serverId) async {
      final api = BaotaSysSafeApi(await _baotaApi(ref, serverId));
      return api.getBlockedIps();
    });

class BaotaFail2banState {
  const BaotaFail2banState({
    required this.running,
    required this.antiInfo,
    required this.whiteIps,
    required this.blackIps,
  });

  final bool running;
  final BaotaFail2banAntiInfo antiInfo;
  final List<String> whiteIps;
  final List<String> blackIps;
}

/// Fail2ban：服务状态、规则列表与黑白名单。
final baotaFail2banStateProvider = FutureProvider.autoDispose
    .family<BaotaFail2banState, int>((ref, serverId) async {
      final api = BaotaFail2banApi(await _baotaApi(ref, serverId));
      final results = await Future.wait([
        api.isRunning(),
        api.getAntiInfo(),
        api.getWhiteIps(),
        api.getBlackIps(),
      ]);
      return BaotaFail2banState(
        running: results[0] as bool,
        antiInfo: results[1] as BaotaFail2banAntiInfo,
        whiteIps: results[2] as List<String>,
        blackIps: results[3] as List<String>,
      );
    });

/// Fail2ban：某条规则的当前封锁详情。
final baotaFail2banRuleStatusProvider = FutureProvider.autoDispose
    .family<BaotaFail2banRuleStatus, ({int serverId, String mode})>(
      (ref, key) async {
        final api = BaotaFail2banApi(await _baotaApi(ref, key.serverId));
        return api.getRuleStatus(key.mode);
      },
    );
