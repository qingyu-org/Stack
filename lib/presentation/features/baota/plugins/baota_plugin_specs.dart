import 'package:flutter/widgets.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

/// 插件中心里需要展示的宝塔插件。
///
/// `candidates` 用于兼容不同面板版本的内部名称：先用首选名探测，失败再试
/// 备用名。只有拿到 `get_soft_find` 的插件信息才算探测成功。
///
/// 网站防篡改（`tamper_proof`）暂不列出：面板已改用 `tamper_core` 等另一套
/// 接口分发，旧插件名在多数面板上探测不到，卡片只能显示“面板未提供该插件”，
/// 用户也没有可用的安装/打开入口。相关接口与页面保留，接入新接口后再加回。
///
/// 网站监控报表的旧版（内部名 `total`）也不再列出：新版 `monitor` 用自己
/// 的一套 `/monitor/*.json` 接口，旧版只能靠和老面板兼容的 `/plugin` 分发，
/// 两套页面维护成本高且容易混淆，App 里只保留新版。
class BaotaPluginSpec {
  const BaotaPluginSpec({
    required this.id,
    required this.candidates,
    required this.icon,
    required this.accent,
  });

  final String id;
  final List<String> candidates;
  final IconData icon;

  /// 0xFF 开头的强调色，页面用低透明度底色与图标着色。
  final int accent;
}

const baotaPluginSpecs = <BaotaPluginSpec>[
  BaotaPluginSpec(
    id: 'monitor',
    candidates: ['monitor'],
    icon: TablerIcons.chart_line,
    accent: 0xFF2AA8A8,
  ),
  BaotaPluginSpec(
    id: 'btwaf',
    candidates: ['btwaf'],
    icon: TablerIcons.shield_lock,
    accent: 0xFF5856D6,
  ),
  BaotaPluginSpec(
    id: 'syssafe',
    candidates: ['syssafe'],
    icon: TablerIcons.lock_square,
    accent: 0xFFE08A1E,
  ),
  BaotaPluginSpec(
    id: 'fail2ban',
    candidates: ['fail2ban'],
    icon: TablerIcons.ban,
    accent: 0xFFE5484D,
  ),
];
