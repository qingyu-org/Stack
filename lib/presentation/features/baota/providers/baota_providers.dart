import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/baota_client.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/storage/storage_service.dart';
import '../../../../data/api/baota/baota_database_api.dart';
import '../../../../data/api/baota/baota_docker_api.dart';
import '../../../../data/api/baota/baota_file_api.dart';
import '../../../../data/api/baota/baota_ftp_api.dart';
import '../../../../data/api/baota/baota_firewall_api.dart';
import '../../../../data/api/baota/baota_plugin_api.dart';
import '../../../../data/api/baota/baota_ssh_security_api.dart';
import '../../../../data/api/baota/baota_task_api.dart';
import '../../../../data/api/baota/baota_waf_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../../data/dto/baota/baota_security_dtos.dart';
import '../../../../data/dto/baota/baota_site_advanced_dtos.dart';
import '../../../../data/dto/baota/baota_site_settings_dto.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../../data/dto/baota/baota_plugin_dto.dart';
import '../../../../data/dto/baota/baota_parsing.dart';
import '../../../../data/repositories_impl/baota_repository_impl.dart';
import '../../../../domain/repositories/baota_repository.dart';
import '../../../../domain/entities/panel_type.dart';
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
      final apiKey =
          await storage.getPanelApiKey(serverId, PanelType.baota) ?? '';
      if (apiKey.isEmpty) {
        throw const BaotaException(BaotaFailureKind.auth, '该服务器没有保存宝塔 API 密钥');
      }
      final settings = await ref.watch(appSettingsControllerProvider.future);
      final client = await createBaotaClient(
        host: server.host,
        port: server.baotaPort,
        apiKey: apiKey,
        isHttps: server.baotaIsHttps,
        requestTimeout: Duration(seconds: settings.requestTimeoutSeconds),
        allowInsecureConnections: server.baotaAllowInsecureConnections,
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

/// 宝塔 MySQL 服务的安装与运行状态。
class BaotaMysqlServiceState {
  const BaotaMysqlServiceState({
    required this.installed,
    required this.running,
  });

  final bool installed;
  final bool running;
}

/// 数据库服务状态；`null` 表示面板没有返回该信息。
///
/// 宝塔在 MySQL 未安装/未启动时也会返回空数据库列表，单看列表无法区分
/// “还没有建库”和“服务没跑”，这里用环境配置补充说明。
final baotaDatabaseServiceProvider = FutureProvider.autoDispose
    .family<BaotaMysqlServiceState?, int>((ref, serverId) async {
      try {
        final client = await ref.watch(baotaClientProvider(serverId).future);
        final config = await BaotaApi(client).getConcifInfo();
        final mysql = config['mysql'];
        if (mysql is! Map) {
          return const BaotaMysqlServiceState(installed: false, running: false);
        }
        final installed = baotaBool(mysql['setup']) ?? false;
        final running = baotaBool(mysql['status']) ?? false;
        return BaotaMysqlServiceState(
          installed: installed,
          running: installed && running,
        );
      } catch (_) {
        return null;
      }
    });

final baotaCronJobsProvider = FutureProvider.autoDispose
    .family<List<BaotaCronJob>, int>((ref, serverId) async {
      final repo = await ref.watch(baotaRepositoryProvider(serverId).future);
      return repo.listCronJobs();
    });

/// 面板后台任务队列（排队中、执行中，以及刚结束的任务）。
///
/// 宝塔默认的 `get_task_lists` 最多返回 10 条并按 id 升序，任务一多就
/// 找不到刚提交的安装任务；这里按 `0` / `-1` / `1` 逐个状态查询再合并，
/// 安装脚本结束后的任务也能对得上，不会因为任务转入“已结束”就丢失。
final baotaBackgroundTasksProvider = FutureProvider.autoDispose
    .family<List<BaotaBackgroundTask>, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      return BaotaTaskApi(client).listRecentTasks();
    });

/// 最近一次提交的 MySQL 安装请求。
///
/// 宝塔的安装接口返回成功不代表任务已经进入后台队列，而且安装等待状态
/// 不应随着数据库页面被销毁而丢失；这里按服务器保留请求信息，页面重新
/// 打开后仍能继续核对任务队列与服务状态。
class BaotaMysqlInstallRequest {
  const BaotaMysqlInstallRequest({
    required this.version,
    required this.requestedAt,
    this.since,
    this.baselineTaskId = '',
    this.panelMessage = '',
    this.taskId = '',
    this.log = '',
    this.pendingTaskId = '',
    this.shellLog = '',
    this.shellLogAt,
    this.taskFinishedAt,
    this.finishChecks = 0,
  });

  final String version;
  final DateTime requestedAt;

  /// 提交时刻，用于匹配“比这次请求更晚创建”的后台任务。
  final DateTime? since;

  /// 提交时任务队列里的最大任务 id，面板不返回任务创建时间时用它兜底。
  final String baselineTaskId;

  /// 面板对安装请求的原始返回消息，未排队时用于说明原因。
  final String panelMessage;

  /// 已匹配到的后台任务 id；任务结束后靠它继续展示结果，避免误把历史
  /// 任务当成这次安装。
  final String taskId;

  /// 最近一次读取到的安装日志尾部。
  final String log;

  /// 面板返回的 `msg_id`：部分面板版本会把它当作后台任务 id，但
  /// `get_task_lists` 未必能查到这条任务。
  final String pendingTaskId;

  /// 面板同步安装时写到 `/tmp/panelShell.pl` 的日志尾部。
  final String shellLog;
  final DateTime? shellLogAt;

  /// 发现任务从活动队列消失的时间，用于确认安装结果时等待一个宽限期。
  final DateTime? taskFinishedAt;
  final int finishChecks;

  BaotaMysqlInstallRequest copyWith({
    String? taskId,
    String? log,
    String? shellLog,
    DateTime? shellLogAt,
    DateTime? taskFinishedAt,
    int? finishChecks,
  }) => BaotaMysqlInstallRequest(
    version: version,
    requestedAt: requestedAt,
    since: since,
    baselineTaskId: baselineTaskId,
    panelMessage: panelMessage,
    taskId: taskId ?? this.taskId,
    log: log ?? this.log,
    pendingTaskId: pendingTaskId,
    shellLog: shellLog ?? this.shellLog,
    shellLogAt: shellLogAt ?? this.shellLogAt,
    taskFinishedAt: taskFinishedAt ?? this.taskFinishedAt,
    finishChecks: finishChecks ?? this.finishChecks,
  );

  /// 面板可能在后台执行的安装任务 id：匹配到的任务，或面板返回的 `msg_id`。
  String get activeTaskId => taskId.isNotEmpty ? taskId : pendingTaskId;

  /// 面板尚未确认安装结束（仍可能同步安装/下载）。
  bool get isPending =>
      DateTime.now().difference(requestedAt) < const Duration(minutes: 30);
}

final baotaMysqlInstallRequestProvider =
    StateProvider.family<BaotaMysqlInstallRequest?, int>(
      (ref, serverId) => null,
    );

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
