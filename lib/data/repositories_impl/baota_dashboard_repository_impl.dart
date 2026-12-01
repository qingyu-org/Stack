import '../../domain/entities/dashboard.dart';
import '../../domain/repositories/dashboard_repository.dart';
import '../api/baota_api.dart';
import '../baota/baota_dashboard_mapper.dart';

/// 宝塔面板的仪表盘实现。
///
/// `GetAllInfo` 一次返回 CPU/内存/负载/网络/磁盘/IO，因此 base 与 current
/// 使用同一个响应，避免概览页每次刷新发两条请求。计划任务与插件数量
/// 只在基础信息刷新时额外统计，失败不影响主数据。
class BaotaDashboardRepository implements DashboardRepository {
  BaotaDashboardRepository(this._api, {required this.host, this.hostname = ''});

  final BaotaApi _api;
  final String host;

  /// 响应里没有 hostname 时显示给用户的服务器名称。
  final String hostname;

  @override
  Future<Dashboard> getDashboard({
    required String ioOption,
    required String netOption,
  }) async {
    final info = await _loadInfo();
    final counts = await _loadCounts();
    return BaotaDashboardMapper.parse(
      info,
      host: host,
      hostname: hostname,
      cronjobCount: counts.cronjobCount,
      appCount: counts.appCount,
    );
  }

  @override
  Future<DashboardBase> getDashboardBase({
    required String ioOption,
    required String netOption,
  }) async {
    final info = await _loadInfo();
    final counts = await _loadCounts();
    return BaotaDashboardMapper.parseBase(
      info,
      host: host,
      hostname: hostname,
      cronjobCount: counts.cronjobCount,
      appCount: counts.appCount,
    );
  }

  @override
  Future<DashboardCurrent> getDashboardCurrent({
    required String ioOption,
    required String netOption,
  }) async {
    final info = await _loadInfo();
    return BaotaDashboardMapper.parseCurrent(info);
  }

  Future<Map<String, dynamic>> _loadInfo() async {
    final info = await _api.getNetWork();
    if (info['disk'] != null && info['cpu'] != null) return info;
    // 极少见的老版本没有 GetNetWork 的完整字段，退回 GetAllInfo。
    try {
      final full = await _api.getAllInfo();
      return {...full, ...info};
    } catch (_) {
      return info;
    }
  }

  @override
  Future<List<String>> getMonitorIoOptions() async => const ['all'];

  @override
  Future<List<String>> getMonitorNetOptions() async => const ['all'];

  Future<({int cronjobCount, int appCount})> _loadCounts() async {
    var cronjobs = 0;
    var apps = 0;
    try {
      cronjobs = (await _api.getCrontab()).length;
    } catch (_) {
      // 计划任务接口不可用时保持 0，页面不阻塞。
    }
    try {
      apps = (await _api.getPlugins())
          .whereType<Map>()
          .where((plugin) => plugin['setup'] == true || plugin['setup'] == 1)
          .length;
    } catch (_) {
      // 插件列表不可用时保持 0。
    }
    return (cronjobCount: cronjobs, appCount: apps);
  }
}
