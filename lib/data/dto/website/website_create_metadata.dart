import 'website_group_dto.dart';

class WebsiteCreateMetadata {
  const WebsiteCreateMetadata({
    required this.websiteRootDir,
    required this.groups,
    this.sitesRootDirOverride,
  });

  final String websiteRootDir;
  final List<WebsiteGroupDto> groups;

  /// 面板的站点根目录与 `websiteRootDir/sites` 规则不同时使用，
  /// 例如宝塔的 `/www/wwwroot`。
  final String? sitesRootDirOverride;

  String get sitesRootDir {
    final override = sitesRootDirOverride;
    if (override != null && override.isNotEmpty) return override;
    if (websiteRootDir.isEmpty) return '/sites';
    return '$websiteRootDir/sites';
  }

  WebsiteGroupDto? get defaultGroup {
    for (final group in groups) {
      if (group.isDefault) return group;
    }
    return groups.isEmpty ? null : groups.first;
  }
}
