import 'baota_parsing.dart';

/// 插件可安装的一个版本（`get_soft_find` 的 `versions` 元素）。
///
/// `version` 是安装时的 `min_version`，`m_version` 是实际安装的版本号；
/// 两者在多数插件中相同，但 MySQL 之类新旧版本安装脚本不同的插件会不同。
class BaotaPluginVersion {
  const BaotaPluginVersion({
    required this.version,
    required this.minVersion,
    this.name = '',
    this.setup = false,
    this.compatibleVersion = '',
  });

  /// 展示给用户的版本号，如 `5.7`、`8.0`。
  final String version;

  /// `install_plugin` 的 `min_version` 参数。
  final String minVersion;

  /// 面板给该版本的展示名，可能为空。
  final String name;

  /// 该版本是否已安装。
  final bool setup;

  /// 该版本兼容的最低面板版本（`get_soft_find` 的 `m_compatible`）。
  ///
  /// 面板只在插件包明确声明了兼容版本时才返回它；用 [isCompatibleWith]
  /// 判断能否安装到当前面板（[requiredPanelVersion] 是它的读取入口）。
  final String compatibleVersion;

  bool get isSelectable => version.isNotEmpty || minVersion.isNotEmpty;

  /// 面板声明的最低兼容面板版本；未声明时为空字符串。
  String get requiredPanelVersion => compatibleVersion.trim();

  /// 该版本是否适用于面板版本 [panelVersion]。
  ///
  /// 面板没声明兼容版本时一律视为兼容；声明了的按点号分段逐位比较
  /// （`"9.9.0" >= "9.6"`）。
  bool isCompatibleWith(String panelVersion) {
    final required = requiredPanelVersion;
    if (required.isEmpty || panelVersion.trim().isEmpty) return true;
    return compareVersions(panelVersion, required) >= 0;
  }

  String get label {
    final displayVersion = version.isNotEmpty ? version : minVersion;
    final base = name.isNotEmpty ? name : displayVersion;
    if (base.isEmpty) return '';
    if (version.isNotEmpty && minVersion.isNotEmpty && version != minVersion) {
      // Some panels return identical display names for different install
      // scripts. Include the selector so the choices remain distinguishable.
      final prefix = name.isEmpty ? displayVersion : '$displayVersion - $base';
      return '$prefix (min $minVersion)';
    }
    // Include the display version when the name alone is too vague.
    if (name.isNotEmpty &&
        displayVersion.isNotEmpty &&
        name != displayVersion) {
      return '$displayVersion · $name';
    }
    return base;
  }

  factory BaotaPluginVersion.fromJson(Map<String, dynamic> json) {
    final version = baotaFirstString(json, ['m_version', 'version']);
    final minVersion = baotaFirstString(json, ['version', 'm_version']);
    return BaotaPluginVersion(
      version: version,
      minVersion: minVersion,
      name: baotaFirstString(json, [
        'name',
        'title',
        'm_title',
        'm_name',
        'ps',
      ]),
      setup: baotaBool(json['setup']) ?? false,
      compatibleVersion: baotaFirstString(json, ['m_compatible']),
    );
  }
}

/// 宝塔软件商店中的一个插件。
///
/// `get_soft_find` 同时返回已安装和未安装的插件：`setup` 表示是否已安装，
/// `status` 是插件运行状态（未安装或已停止时同样为 `false`，不能当作接口
/// 失败），`versions` 提供可安装版本。字段在不同面板版本中可能是字符串或
/// 数字，统一通过容错解析读取。
class BaotaPluginInfo {
  const BaotaPluginInfo({
    required this.name,
    required this.title,
    required this.description,
    required this.installed,
    this.running = false,
    required this.installedVersion,
    required this.availableVersion,
    required this.availableMinVersion,
    required this.canInstall,
    this.versions = const [],
    this.panelVersion = '',
  });

  final String name;
  final String title;
  final String description;
  final bool installed;

  /// 插件服务是否正在运行；未安装时为 `false`。
  final bool running;
  final String installedVersion;
  final String availableVersion;

  /// `install_plugin` 的 `min_version` 参数；部分插件为空。
  final String availableMinVersion;
  final bool canInstall;

  /// 面板返回的全部可安装版本；旧面板没有 `versions` 时为空列表。
  final List<BaotaPluginVersion> versions;

  /// 当前面板版本（`get_soft_find` 的 `panel_version`）。
  ///
  /// 面板据此判断插件包能否安装；旧面板不返回时为空字符串。
  final String panelVersion;

  /// 可以在安装时选择的版本，按面板顺序去重。
  ///
  /// MySQL 插件的 `versions` 并不只包含 MySQL：面板把同一插件下可安装的
  /// 其它软件也列了进去（AliSQL、GreatSQL，以及 `mariadb_10.11` 这类
  /// MariaDB 版本），数据库面板下再展示一次会让用户误以为有十几个
  /// MySQL 版本。这里只保留用户要安装的那一类，MariaDB 等兄弟组件在
  /// 面板的软件商店里安装。
  List<BaotaPluginVersion> get selectableVersions {
    final seen = <String>{};
    final family = _familyOf(name);
    return [
      for (final item in versions)
        if (item.isSelectable &&
            _familyOfVersion(item) == family &&
            seen.add(item.label))
          item,
    ];
  }

  /// 能在当前面板上安装的版本；面板没声明兼容版本时全部可用。
  List<BaotaPluginVersion> get supportedVersions {
    final current = panelVersion.trim();
    if (current.isEmpty) return selectableVersions;
    return [
      for (final item in selectableVersions)
        if (item.isCompatibleWith(current)) item,
    ];
  }

  /// 面板返回了可安装版本，但没有一个适用于当前面板版本。
  ///
  /// 此时面板会以“当前面板版本不支持该插件版本/更新面板”之类的提示拒绝
  /// 安装；提前识别出来，界面直接说明原因，而不是留一个点了必失败的按钮。
  bool get hasIncompatibleVersions =>
      panelVersion.trim().isNotEmpty &&
      selectableVersions.isNotEmpty &&
      supportedVersions.isEmpty;

  /// 一个版本条目所属的软件类别；版本号或展示名任一带了兄弟软件前缀即归它。
  static String _familyOfVersion(BaotaPluginVersion item) {
    for (final raw in [item.version, item.minVersion, item.name]) {
      if (raw.trim().isEmpty) continue;
      final family = _familyOf(raw);
      if (family != 'mysql') return family;
    }
    return 'mysql';
  }

  /// 版本号所属的软件类别；面板用同名前缀区分同一插件下的不同软件。
  static String _familyOf(String raw) {
    final text = raw.toLowerCase().trim();
    if (text.isEmpty) return '';
    if (text.startsWith('greatsql') || text.contains('great sql')) {
      return 'greatsql';
    }
    if (text.startsWith('alisql') || text.contains('ali sql')) return 'alisql';
    if (text.startsWith('mariadb') ||
        text.startsWith('maria_') ||
        RegExp(r'^maria\s*\d').hasMatch(text)) {
      return 'mariadb';
    }
    return 'mysql';
  }

  factory BaotaPluginInfo.fromJson(
    String fallbackName,
    Map<String, dynamic> json,
  ) {
    final versions = json['versions'];
    final parsedVersions = versions is List
        ? [
            for (final item in versions)
              if (item is Map)
                BaotaPluginVersion.fromJson(Map<String, dynamic>.from(item))
              else if (item != null)
                BaotaPluginVersion(
                  version: '$item'.trim(),
                  minVersion: '$item'.trim(),
                ),
          ]
        : const <BaotaPluginVersion>[];
    final first = parsedVersions.isEmpty ? null : parsedVersions.first;
    final available = first?.version ?? '';
    final minVersion = first?.minVersion ?? '';
    final installed = baotaBool(json['setup']) ?? false;
    final running = baotaBool(json['status']) ?? false;
    // 当前面板版本：部分面板把它放在 `msg` 里，而不是顶层。
    final panelVersion = _firstOf(
      json,
      const ['panel_version'],
      fallback: json['msg'] is Map
          ? Map<String, dynamic>.from(json['msg'] as Map)
          : null,
    );
    final info = BaotaPluginInfo(
      name: baotaFirstString(json, ['name']).isEmpty
          ? fallbackName
          : baotaFirstString(json, ['name']),
      title: baotaFirstString(json, ['title', 'name']),
      description: baotaFirstString(json, ['ps', 'description']),
      installed: installed,
      running: running,
      installedVersion: baotaFirstString(json, ['version', 'm_version']),
      availableVersion: available,
      availableMinVersion: minVersion,
      canInstall: false,
      versions: parsedVersions,
      panelVersion: panelVersion,
    );
    // 所有版本都声明了兼容版本且都不满足时，面板必然拒绝安装。
    final canInstall =
        !installed && available.isNotEmpty && !info.hasIncompatibleVersions;
    return BaotaPluginInfo(
      name: info.name,
      title: info.title,
      description: info.description,
      installed: info.installed,
      running: info.running,
      installedVersion: info.installedVersion,
      availableVersion: info.availableVersion,
      availableMinVersion: info.availableMinVersion,
      canInstall: canInstall,
      versions: info.versions,
      panelVersion: info.panelVersion,
    );
  }

  static String _firstOf(
    Map<String, dynamic> primary,
    List<String> keys, {
    Map<String, dynamic>? fallback,
  }) {
    final value = baotaFirstString(primary, keys);
    if (value.isNotEmpty) return value;
    return fallback == null ? '' : baotaFirstString(fallback, keys);
  }
}

/// 按点号分段比较两个版本号（`"9.9.0"`、`"1.2"`），数值逐位比较。
///
/// 无法解析成数字的段按 0 处理，只有面板版本整体低于要求时才返回负数。
int compareVersions(String a, String b) {
  final left = a.trim().split(RegExp(r'[.\-_+]'));
  final right = b.trim().split(RegExp(r'[.\-_+]'));
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final x = i < left.length ? int.tryParse(left[i]) ?? 0 : 0;
    final y = i < right.length ? int.tryParse(right[i]) ?? 0 : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

/// 插件包下载进度（`/plugin?action=get_download_speed`）。
///
/// 只有面板正在下载插件包时才有进度；下载结束后面板会清除缓存，
/// 此时接口返回 `status: false`，由 [fromJson] 转成 `null`。
class BaotaPluginDownloadSpeed {
  const BaotaPluginDownloadSpeed({
    required this.downloadedBytes,
    required this.totalBytes,
    required this.percent,
    this.speedBytesPerSecond = 0,
    this.remainingSeconds = 0,
  });

  final int downloadedBytes;
  final int totalBytes;

  /// 下载百分比（0-100）。
  final double percent;
  final int speedBytesPerSecond;
  final int remainingSeconds;

  static BaotaPluginDownloadSpeed? fromJson(Object? value) {
    if (value is! Map) return null;
    final map = Map<String, dynamic>.from(value);
    final status = baotaBool(map['status']);
    if (status == false) return null;
    final payload = map['msg'] is Map
        ? Map<String, dynamic>.from(map['msg'] as Map)
        : map;
    final percent = _numberOf(payload['down_pre'] ?? payload['percent']);
    if (percent == null) return null;
    return BaotaPluginDownloadSpeed(
      downloadedBytes: _intOf(payload['down_size']) ?? 0,
      totalBytes: _intOf(payload['total_size']) ?? 0,
      percent: percent.clamp(0, 100).toDouble(),
      speedBytesPerSecond: _intOf(payload['sec_speed']) ?? 0,
      remainingSeconds: _intOf(payload['need_time']) ?? 0,
    );
  }

  static double? _numberOf(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static int? _intOf(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
