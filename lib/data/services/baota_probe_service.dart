import '../../core/network/baota_client.dart';
import '../../domain/entities/panel_edition.dart';
import '../../domain/entities/panel_node.dart';
import '../../domain/entities/panel_probe_result.dart';
import '../api/baota/baota_system_api.dart';
import '../api/baota_api.dart';

/// 宝塔面板版本/授权探测。
///
/// 先确认 `GetSystemTotal` 可读（也验证签名与 IP 白名单），再尝试安全扫描
/// 和插件列表判断专业版。任何附加探测失败都只降低档位，不会让添加面板
/// 流程失败。
class BaotaProbeService {
  const BaotaProbeService._();

  static Future<PanelProbeResult> detect(BaotaApi api) async {
    final total = await api.getSystemTotal();
    final version = total['version']?.toString().trim() ?? '';
    final system = total['system']?.toString().trim() ?? '';

    var edition = PanelEdition.basic;
    var note = '未探测到专业版授权，按基础版展示';
    final evidence = <String>[];

    try {
      final scan = await api.getSecurityScan();
      final hasScanData =
          scan['security'] is List ||
          scan['risk'] is List ||
          scan['score'] != null;
      if (hasScanData) {
        edition = PanelEdition.pro;
        evidence.add('安全扫描接口可用');
      }
    } catch (_) {
      // 基础版或接口被裁剪，保持基础版。
    }

    try {
      final plugins = await api.getPlugins();
      final installedPro = plugins.whereType<Map>().any((plugin) {
        final setup = plugin['setup'] == true || plugin['setup'] == 1;
        final isProPlugin =
            plugin['panel_pro'] == 1 || plugin['panel_ltd'] == 1;
        final endtime = plugin['endtime'];
        final licensed =
            endtime is num
                ? endtime < 0 ||
                      endtime * 1000 >
                          DateTime.now().millisecondsSinceEpoch
                : true;
        return setup && isProPlugin && licensed;
      });
      if (installedPro) {
        edition = PanelEdition.pro;
        evidence.add('已安装专业版插件');
      }
    } catch (_) {
      // 插件接口不可用不影响版本展示。
    }

    if (edition == PanelEdition.pro) {
      note = evidence.isEmpty ? '已检测到专业版特征' : evidence.join(' · ');
    }

    return PanelProbeResult(
      isPro: edition == PanelEdition.pro,
      nodes: [PanelNode.local()],
      nodeApiAvailable: false,
      licenseStatus: edition == PanelEdition.pro ? 'pro' : 'basic',
      apiError: '',
      panelProductName: '宝塔面板',
      panelVersion: version.isEmpty ? _versionFromSystem(system) : version,
      edition: edition,
      editionNote: note,
    );
  }

  /// 旧版宝塔详情页/连接测试使用的轻量探测。
  ///
  /// 只读取系统总览并验证签名；保留该方法以避免旧页面和测试需要大改。
  static Future<PanelProbeResult> detectClient(BaotaClient client) async {
    final overview = await BaotaSystemApi(client).getOverview();
    return PanelProbeResult(
      isPro: false,
      nodes: [PanelNode.local(version: overview.system)],
      nodeApiAvailable: false,
    );
  }

  static String _versionFromSystem(String system) {
    final match = RegExp(r'(\d+(?:\.\d+){1,3})').firstMatch(system);
    return match?.group(1) ?? '';
  }
}
