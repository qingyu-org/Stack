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
  });

  /// 展示给用户的版本号，如 `5.7`、`8.0`。
  final String version;

  /// `install_plugin` 的 `min_version` 参数。
  final String minVersion;

  /// 面板给该版本的展示名，可能为空。
  final String name;

  /// 该版本是否已安装。
  final bool setup;

  bool get isSelectable => version.isNotEmpty || minVersion.isNotEmpty;

  String get label => name.isNotEmpty ? name : version;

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
            seen.add('${item.version}|${item.minVersion}'))
          item,
    ];
  }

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
                BaotaPluginVersion.fromJson(Map<String, dynamic>.from(item)),
          ]
        : const <BaotaPluginVersion>[];
    final firstVersion = versions is List && versions.isNotEmpty
        ? (versions.first is Map
              ? Map<String, dynamic>.from(versions.first as Map)
              : const <String, dynamic>{})
        : const <String, dynamic>{};
    final available = baotaFirstString(firstVersion, ['m_version', 'version']);
    final minVersion = baotaFirstString(firstVersion, ['version']);
    final installed = baotaBool(json['setup']) ?? false;
    final running = baotaBool(json['status']) ?? false;
    return BaotaPluginInfo(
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
      canInstall: !installed && available.isNotEmpty,
      versions: parsedVersions,
    );
  }
}
