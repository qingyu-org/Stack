import 'baota_parsing.dart';

/// 宝塔软件商店中的一个插件。
///
/// `get_soft_find` 同时返回已安装和未安装的插件：`setup` 表示是否已安装，
/// `versions` 提供可安装版本。字段在不同面板版本中可能是字符串或数字，
/// 统一通过容错解析读取。
class BaotaPluginInfo {
  const BaotaPluginInfo({
    required this.name,
    required this.title,
    required this.description,
    required this.installed,
    required this.installedVersion,
    required this.availableVersion,
    required this.availableMinVersion,
    required this.canInstall,
  });

  final String name;
  final String title;
  final String description;
  final bool installed;
  final String installedVersion;
  final String availableVersion;

  /// `install_plugin` 的 `min_version` 参数；部分插件为空。
  final String availableMinVersion;
  final bool canInstall;

  factory BaotaPluginInfo.fromJson(
    String fallbackName,
    Map<String, dynamic> json,
  ) {
    final versions = json['versions'];
    final firstVersion = versions is List && versions.isNotEmpty
        ? (versions.first is Map
              ? Map<String, dynamic>.from(versions.first as Map)
              : const <String, dynamic>{})
        : const <String, dynamic>{};
    final available = baotaFirstString(firstVersion, ['m_version', 'version']);
    final minVersion = baotaFirstString(firstVersion, ['version']);
    final installed = baotaBool(json['setup']) ?? false;
    return BaotaPluginInfo(
      name: baotaFirstString(json, ['name']).isEmpty
          ? fallbackName
          : baotaFirstString(json, ['name']),
      title: baotaFirstString(json, ['title', 'name']),
      description: baotaFirstString(json, ['ps', 'description']),
      installed: installed,
      installedVersion: baotaFirstString(json, ['version', 'm_version']),
      availableVersion: available,
      availableMinVersion: minVersion,
      canInstall: !installed && available.isNotEmpty,
    );
  }
}
