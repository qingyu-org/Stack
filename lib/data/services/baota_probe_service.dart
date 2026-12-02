import 'dart:convert';

import '../../core/network/baota_client.dart';
import '../../domain/entities/panel_edition.dart';
import '../../domain/entities/panel_node.dart';
import '../../domain/entities/panel_probe_result.dart';
import '../api/baota/baota_file_api.dart';
import '../api/baota/baota_system_api.dart';
import '../api/baota_api.dart';

/// 宝塔面板版本/授权探测。
///
/// 先确认 `GetSystemTotal` 可读（也验证签名与 IP 白名单），再通过面板的
/// 授权文件识别档位：
/// - `/www/server/panel/data/licenes.pl`：是否已授权；
/// - `/www/server/panel/data/plugin_list.pl`：云端插件列表缓存中的 `ltd`
///   （企业版）与 `pro`（专业版）到期时间。
///
/// `-1` 表示永久授权，`0` 表示未购买，正数表示到期时间戳。文件接口不可用
/// 时才退回安全扫描/插件特征推断，并在说明里标明依据。
class BaotaProbeService {
  const BaotaProbeService._();

  static const _licenseFile = '/www/server/panel/data/licenes.pl';
  static const _pluginListFile = '/www/server/panel/data/plugin_list.pl';

  static Future<PanelProbeResult> detect(BaotaApi api) async {
    final total = await api.getSystemTotal();
    final version = total['version']?.toString().trim() ?? '';
    final system = total['system']?.toString().trim() ?? '';

    var edition = PanelEdition.unknown;
    var note = '未能确认授权档位';
    var allowFeatureFallback = false;

    try {
      final fileApi = BaotaFileApi(api.client);
      final licensed = await _isLicensed(fileApi);
      if (licensed == null) {
        // 授权文件接口不可读，才允许用安全扫描/插件特征兜底。
        allowFeatureFallback = true;
        note = '无法读取授权文件，未确认面板档位';
      } else if (!licensed) {
        edition = PanelEdition.basic;
        note = '未检测到付费授权，按基础版展示';
      } else {
        final tier = await _detectPaidTier(fileApi);
        edition = tier.edition;
        note = tier.note;
      }
    } catch (_) {
      allowFeatureFallback = true;
      note = '授权文件不可读，未确认面板档位';
    }

    // 只有授权文件接口不可用时才用功能特征推断；已授权但档位不明时保持
    // unknown，避免把企业版/过期授权误标成专业版。
    if (edition == PanelEdition.unknown && allowFeatureFallback) {
      final fallback = await _detectFeatureEvidence(api);
      if (fallback != null) {
        edition = fallback;
        note = '文件接口不可用，按专业版特征推断';
      }
    }

    return PanelProbeResult(
      isPro: edition.isPro,
      nodes: [PanelNode.local()],
      nodeApiAvailable: false,
      licenseStatus: edition.storageName,
      apiError: '',
      panelProductName: '宝塔面板',
      panelVersion: version.isEmpty ? _versionFromSystem(system) : version,
      edition: edition,
      editionNote: note,
    );
  }

  /// 返回 `true` 已授权、`false` 未授权、`null` 无法判断。
  static Future<bool?> _isLicensed(BaotaFileApi fileApi) async {
    try {
      final body = await fileApi.getFileBody(_licenseFile);
      return parseLicenseFlag(body.data);
    } catch (_) {
      return null;
    }
  }

  /// 只把明确的值转成布尔；未知内容返回 `null`，避免误标为基础版。
  static bool? parseLicenseFlag(String raw) {
    final value = raw.trim().toLowerCase();
    if (value == 'true' || value == '1' || value == 'yes') return true;
    if (value == 'false' || value == '0' || value == 'no') return false;
    return null;
  }

  static Future<({PanelEdition edition, String note})> _detectPaidTier(
    BaotaFileApi fileApi,
  ) async {
    try {
      final body = await fileApi.getFileBody(_pluginListFile);
      return parsePluginListEdition(body.data);
    } catch (_) {
      // 插件缓存缺失或格式变化时无法区分专业版/企业版。
    }
    return (edition: PanelEdition.unknown, note: '已检测到付费授权，但未能区分专业版/企业版');
  }

  /// 解析面板缓存的插件列表中的授权时间戳。
  ///
  /// 独立成公开方法便于单元测试：`ltd`（企业版）优先于 `pro`（专业版），
  /// `-1` 为永久授权、`0` 为未购买、正数为到期时间戳。
  static ({PanelEdition edition, String note}) parsePluginListEdition(
    String raw, {
    DateTime? now,
  }) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final current = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
        final ltd = _asInt(decoded['ltd']);
        final pro = _asInt(decoded['pro']);
        if (_isActive(ltd, current)) {
          return (
            edition: PanelEdition.enterprise,
            note: _licenseNote('企业版', ltd),
          );
        }
        if (_isActive(pro, current)) {
          return (edition: PanelEdition.pro, note: _licenseNote('专业版', pro));
        }
      }
    } catch (_) {
      // 交给调用方降级。
    }
    return (edition: PanelEdition.unknown, note: '已检测到付费授权，但未能区分专业版/企业版');
  }

  /// 仅用于文件接口不可用的场景。
  static Future<PanelEdition?> _detectFeatureEvidence(BaotaApi api) async {
    try {
      final scan = await api.getSecurityScan();
      final hasScanData =
          scan['security'] is List ||
          scan['risk'] is List ||
          scan['score'] != null;
      if (hasScanData) return PanelEdition.pro;
    } catch (_) {
      // 安全扫描不可用时继续检查插件特征。
    }
    try {
      final plugins = await api.getPlugins();
      final hasLicensedPlugin = plugins.whereType<Map>().any((plugin) {
        final setup = plugin['setup'] == true || plugin['setup'] == 1;
        final isProPlugin =
            plugin['panel_pro'] == 1 || plugin['panel_ltd'] == 1;
        final endtime = plugin['endtime'];
        final licensed = endtime is num
            ? endtime < 0 ||
                  endtime * 1000 > DateTime.now().millisecondsSinceEpoch
            : true;
        return setup && isProPlugin && licensed;
      });
      if (hasLicensedPlugin) return PanelEdition.pro;
    } catch (_) {
      // 插件接口不可用。
    }
    return null;
  }

  static bool _isActive(int? value, int now) {
    if (value == null || value == 0) return false;
    if (value < 0) return true;
    return value > now;
  }

  static String _licenseNote(String label, int? value) {
    if (value == null || value < 0) return '$label · 永久授权';
    final date = DateTime.fromMillisecondsSinceEpoch(value * 1000);
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$label · 授权至 ${date.year}-$month-$day';
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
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
