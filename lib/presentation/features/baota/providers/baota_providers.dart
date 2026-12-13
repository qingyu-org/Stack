import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/baota_client.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/storage/storage_service.dart';
import '../../../../data/api/baota/baota_database_api.dart';
import '../../../../data/api/baota/baota_deployment_api.dart';
import '../../../../data/api/baota/baota_docker_api.dart';
import '../../../../data/api/baota/baota_file_api.dart';
import '../../../../data/api/baota/baota_ftp_api.dart';
import '../../../../data/api/baota/baota_java_api.dart';
import '../../../../data/api/baota/baota_firewall_api.dart';
import '../../../../data/api/baota/baota_plugin_api.dart';
import '../../../../data/api/baota/baota_ssh_security_api.dart';
import '../../../../data/api/baota/baota_task_api.dart';
import '../../../../data/api/baota/baota_system_api.dart';
import '../../../../data/api/baota/baota_waf_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../../data/dto/baota/baota_security_dtos.dart';
import '../../../../data/dto/baota/baota_site_advanced_dtos.dart';
import '../../../../data/dto/baota/baota_site_settings_dto.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../../data/dto/baota/baota_plugin_dto.dart';
import '../../../../data/repositories_impl/baota_repository_impl.dart';
import '../../../../domain/repositories/baota_repository.dart';
import '../../settings/providers/app_settings_provider.dart';

/// 按服务器 id 构建宝塔仓库。
///
/// 每个仓库持有独立的 [BaotaClient]，面板地址 / API Key / 超时变更后
/// 由 `invalidate` 重建，避免旧凭据残留。
final baotaRepositoryProvider = FutureProvider.autoDispose
    .family<BaotaRepository, int>((ref, serverId) async {
      final storage = ref.watch(storageServiceProvider);
      final server = await storage.getServer(serverId);
      if (server == null) {
        throw StateError('服务器不存在: $serverId');
      }
      final apiKey = await storage.getApiKey(serverId) ?? '';
      if (apiKey.isEmpty) {
        throw const BaotaException(BaotaFailureKind.auth, '该服务器没有保存宝塔 API 密钥');
      }
      final settings = await ref.watch(appSettingsControllerProvider.future);
      final client = await createBaotaClient(
        host: server.host,
        port: server.port,
        apiKey: apiKey,
        isHttps: server.isHttps,
        requestTimeout: Duration(seconds: settings.requestTimeoutSeconds),
        allowInsecureConnections: server.allowInsecureConnections,
      );
      ref.onDispose(client.dispose);
      return BaotaRepositoryImpl(client, fallbackHostname: server.displayName);
    });

final baotaOverviewProvider = FutureProvider.autoDispose
    .family<BaotaOverview, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      // 宝塔没有公开的“读取主机名”接口，仓库已用服务器名称兜底。
      return repo.getOverview();
    });

final baotaSitesProvider = FutureProvider.autoDispose
    .family<List<BaotaSite>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listSites();
    });

final baotaDatabasesProvider = FutureProvider.autoDispose
    .family<List<BaotaDatabase>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listDatabases();
    });

/// 数据库服务是否可用；`null` 表示面板没有返回该信息。
///
/// 宝塔在 MySQL 未安装/未启动时也会返回空数据库列表，单看列表无法区分
/// “还没有建库”和“服务没跑”，这里用环境配置补充说明。
final baotaDatabaseServiceProvider = FutureProvider.autoDispose
    .family<bool?, int>((ref, serverId) async {
      try {
        final client = await ref.watch(baotaClientProvider(serverId).future);
        final config = await BaotaApi(client).getConcifInfo();
        final mysql = config['mysql'];
        if (mysql is! Map) return null;
        final setup = mysql['setup'] == true || mysql['setup'] == 1;
        final status = mysql['status'] == true || mysql['status'] == 1;
        return setup && status;
      } catch (_) {
        return null;
      }
    });

final baotaCronJobsProvider = FutureProvider.autoDispose
    .family<List<BaotaCronJob>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listCronJobs();
    });

/// 面板后台任务队列。
final baotaBackgroundTasksProvider = FutureProvider.autoDispose
    .family<List<BaotaBackgroundTask>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaTaskApi(client).listTasks();
    });

/// Java（Spring Boot / Tomcat）项目。
final baotaJavaProjectsProvider = FutureProvider.autoDispose
    .family<List<BaotaJavaProject>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaJavaApi(client).listProjects();
    });

/// 一键部署软件包。
final baotaDeployPackagesProvider = FutureProvider.autoDispose
    .family<List<BaotaDeployPackage>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaDeploymentApi(client).listPackages();
    });

/// FTP 账户列表。
final baotaFtpUsersProvider = FutureProvider.autoDispose
    .family<List<BaotaFtpUser>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaFtpApi(client).listUsers();
    });

final baotaDockerContainersProvider = FutureProvider.autoDispose
    .family<List<BaotaDockerContainer>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listDockerContainers();
    });

/// Docker 资源列表（镜像 / 数据卷 / 网络 / Compose 项目）。
final baotaDockerImagesProvider = FutureProvider.autoDispose
    .family<List<BaotaDockerImage>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaDockerApi(client).listImages();
    });

final baotaDockerVolumesProvider = FutureProvider.autoDispose
    .family<List<BaotaDockerVolume>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaDockerApi(client).listVolumes();
    });

final baotaDockerNetworksProvider = FutureProvider.autoDispose
    .family<List<BaotaDockerNetwork>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaDockerApi(client).listNetworks();
    });

final baotaDockerProjectsProvider = FutureProvider.autoDispose
    .family<List<BaotaDockerProject>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaDockerApi(client).listProjects();
    });

/// 已部署的 Docker Compose 项目。
final baotaComposeProjectsProvider = FutureProvider.autoDispose
    .family<List<BaotaDockerProject>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaDockerApi(client).listComposeProjects();
    });

/// Docker 应用商店目录。
final baotaDockerAppsProvider = FutureProvider.autoDispose
    .family<List<BaotaDockerApp>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaDockerApi(client).listApps();
    });

typedef BaotaFilesKey = ({int serverId, String path});

/// 宝塔文件列表。路径与服务器一起作为 family key，切换目录时各自缓存。
final baotaFilesProvider = FutureProvider.autoDispose
    .family<BaotaFileList, BaotaFilesKey>((ref, key) async {
      final repo = await ref.watch(
        baotaRepositoryProvider(key.serverId).future,
      );
      return repo.listFiles(key.path);
    });

/// Nginx 防火墙概览；未安装插件时为 `null`。
final baotaWafProvider = FutureProvider.autoDispose
    .family<BaotaWafOverview?, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.getWafOverview();
    });

/// Nginx 防火墙设置（全局/日志/规则开关）。
final baotaWafConfigProvider = FutureProvider.autoDispose
    .family<BaotaWafConfig, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.getWafConfig();
    });

/// WAF 入口是否展示：只在已安装并启用插件时出现。
final baotaWafAvailableProvider = FutureProvider.autoDispose.family<bool, int>((
  ref,
  serverId,
) async {
  final waf = await ref.watch(baotaWafProvider(serverId).future);
  return waf != null;
});

/// 系统防火墙状态与放行端口。
final baotaFirewallProvider = FutureProvider.autoDispose
    .family<BaotaFirewallSnapshot, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      final api = BaotaFirewallApi(client);
      final status = await api.getStatus();
      final rules = await api.listRules();
      return BaotaFirewallSnapshot(status: status, rules: rules);
    });

/// SSH 安全配置。
final baotaSshConfigProvider = FutureProvider.autoDispose
    .family<BaotaSshConfig, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaSshSecurityApi(client).getConfig();
    });

/// SSH 安全基线检测结果。
final baotaSshScanProvider = FutureProvider.autoDispose
    .family<List<BaotaSshScanItem>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaSshSecurityApi(client).scan();
    });

/// 已安装环境（Nginx / PHP / MySQL / Redis / Memcached / FTP）的版本与状态。
final baotaEnvironmentProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaApi(client).getConcifInfo();
    });

/// 系统监控的实时网络/负载明细。
final baotaNetworkDetailProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaSystemApi(client).getNetworkDetail();
    });

/// 站点高级设置（PHP 版本、默认文档、运行目录、限流、密码访问）。
final baotaSiteSettingsProvider = FutureProvider.autoDispose
    .family<
      BaotaSiteSettings,
      ({int serverId, int websiteId, String siteName})
    >((ref, key) async {
      final client = await ref.watch(baotaClientProvider(key.serverId).future);
      final api = BaotaApi(client);

      Future<T?> safe<T>(Future<T> Function() action) async {
        try {
          return await action();
        } catch (_) {
          return null;
        }
      }

      final results = await Future.wait<Object?>([
        safe(() => api.getSitePhpVersion(key.siteName)),
        safe(api.getPhpVersions),
        safe(() => api.getSiteIndex(key.websiteId)),
        safe(() => api.getSiteRunPath(key.websiteId)),
        safe(() => api.getSiteLimitNet(key.websiteId)),
        safe(() => api.getSiteHasPwd(key.websiteId)),
      ]);
      if (results.every((result) => result == null)) {
        throw const FormatException('site settings unavailable');
      }
      return BaotaSiteSettings.fromResponses(
        phpJson: results[0] as Map<String, dynamic>? ?? const {},
        phpVersionsJson: results[1] as List<dynamic>? ?? const [],
        indexFiles: results[2] as List<String>? ?? const [],
        runPathJson: results[3] as Map<String, dynamic>? ?? const {},
        limitJson: results[4] as Map<String, dynamic>? ?? const {},
        passwordEnabled: results[5] as bool? ?? false,
        // 部分接口失败时保留失败标记，页面据此禁用对应区块而不是把默认值当成配置。
        phpLoaded: results[0] != null,
        phpVersionsLoaded: results[1] != null,
        indexLoaded: results[2] != null,
        runPathLoaded: results[3] != null,
        limitLoaded: results[4] != null,
        passwordLoaded: results[5] != null,
      );
    });

/// 站点重定向规则。
final baotaSiteRedirectsProvider = FutureProvider.autoDispose
    .family<List<BaotaRedirectRule>, ({int serverId, String siteName})>((
      ref,
      key,
    ) async {
      final client = await ref.watch(baotaClientProvider(key.serverId).future);
      return BaotaApi(client).getSiteRedirects(key.siteName);
    });

/// 站点反向代理规则。
final baotaSiteProxiesProvider = FutureProvider.autoDispose
    .family<List<BaotaProxyRule>, ({int serverId, String siteName})>((
      ref,
      key,
    ) async {
      final client = await ref.watch(baotaClientProvider(key.serverId).future);
      return BaotaApi(client).getSiteProxies(key.siteName);
    });

/// 文件回收站（宝塔）。
final baotaRecycleBinProvider = FutureProvider.autoDispose
    .family<BaotaRecycleBin, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaFileApi(client).getRecycleBin();
    });

/// MySQL 用户列表。
final baotaMysqlUsersProvider = FutureProvider.autoDispose
    .family<List<BaotaMysqlUser>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaDatabaseApi(client).listMysqlUsers();
    });

/// 软件商店插件状态（安装/未安装、可安装版本）。
final baotaPluginProvider = FutureProvider.autoDispose
    .family<BaotaPluginInfo?, ({int serverId, String name})>((ref, key) async {
      final client = await ref.watch(baotaClientProvider(key.serverId).future);
      return BaotaPluginApi(client).find(key.name);
    });

/// Nginx 防火墙近 7 天拦截趋势。
///
/// 每天一次轻量查询（`limit=1` 只取总数），失败的一天保留为 `null`，
/// 图表不会把未知值画成 0。
final baotaWafTrendProvider = FutureProvider.autoDispose
    .family<List<BaotaWafTrendPoint>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      final api = BaotaWafApi(BaotaApi(client));
      final now = DateTime.now();
      final start = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 6));
      String dateOf(DateTime day) =>
          '${day.year}-${day.month.toString().padLeft(2, '0')}-'
          '${day.day.toString().padLeft(2, '0')}';
      return Future.wait([
        for (var i = 0; i < 7; i++)
          () async {
            final day = start.add(Duration(days: i));
            final date = dateOf(day);
            try {
              final page = await api.getLogs(
                limit: 1,
                startTime: date,
                endTime: date,
              );
              return BaotaWafTrendPoint(date: day, count: page.reportedTotal);
            } catch (_) {
              return BaotaWafTrendPoint(date: day, count: null);
            }
          }(),
      ]);
    });
