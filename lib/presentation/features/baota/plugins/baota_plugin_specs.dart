import 'package:flutter/widgets.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

/// 插件中心里需要展示的宝塔插件。
///
/// `candidates` 用于兼容不同面板版本的内部名称：先用首选名探测，失败再试
/// 备用名。只有拿到 `get_soft_find` 的插件信息才算探测成功。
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
    candidates: ['total'],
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
    id: 'tamper_proof',
    // 插件中心页面按 tamper_proof 的方法集适配；tamper_core/重构版是另一套
    // 企业版接口，不能复用本页的读写方法。
    candidates: ['tamper_proof'],
    icon: TablerIcons.shield_check,
    accent: 0xFF34A853,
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
