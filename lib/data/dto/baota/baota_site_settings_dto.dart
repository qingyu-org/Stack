/// 宝塔站点 PHP 版本选项。
class BaotaPhpVersion {
  const BaotaPhpVersion({
    required this.version,
    required this.name,
    required this.installed,
  });

  /// `00` 表示静态站点，`74` 表示 PHP 7.4。
  final String version;
  final String name;
  final bool installed;

  bool get isStatic => version == '00';

  String get displayVersion {
    if (isStatic) return name;
    if (RegExp(r'^\d{2}$').hasMatch(version)) {
      return '${version[0]}.${version[1]}';
    }
    return version;
  }

  factory BaotaPhpVersion.fromJson(Map<String, dynamic> json) {
    return BaotaPhpVersion(
      version: '${json['version'] ?? ''}'.trim(),
      name: '${json['name'] ?? ''}'.trim(),
      installed: json['status'] == true,
    );
  }
}

/// 宝塔站点高级设置的一次性快照。
class BaotaSiteSettings {
  const BaotaSiteSettings({
    required this.phpVersion,
    required this.phpVersions,
    required this.indexFiles,
    required this.runPath,
    required this.runDirs,
    required this.perServerLimit,
    required this.perIpLimit,
    required this.rateKb,
    required this.passwordEnabled,
    this.phpLoaded = true,
    this.phpVersionsLoaded = true,
    this.indexLoaded = true,
    this.runPathLoaded = true,
    this.limitLoaded = true,
    this.passwordLoaded = true,
  });

  final String phpVersion;
  final List<BaotaPhpVersion> phpVersions;
  final List<String> indexFiles;
  final String runPath;
  final List<String> runDirs;
  final int perServerLimit;
  final int perIpLimit;
  final int rateKb;
  final bool passwordEnabled;

  /// 各区块的读取结果；读取失败时字段只是占位默认值，不能当作有效配置。
  final bool phpLoaded;
  final bool phpVersionsLoaded;
  final bool indexLoaded;
  final bool runPathLoaded;
  final bool limitLoaded;
  final bool passwordLoaded;

  bool get limitEnabled => perServerLimit > 0 || perIpLimit > 0 || rateKb > 0;

  factory BaotaSiteSettings.fromResponses({
    required Map<String, dynamic> phpJson,
    required List<dynamic> phpVersionsJson,
    required List<String> indexFiles,
    required Map<String, dynamic> runPathJson,
    required Map<String, dynamic> limitJson,
    required bool passwordEnabled,
    bool phpLoaded = true,
    bool phpVersionsLoaded = true,
    bool indexLoaded = true,
    bool runPathLoaded = true,
    bool limitLoaded = true,
    bool passwordLoaded = true,
  }) {
    final rawDirs = runPathJson['dirs'];
    return BaotaSiteSettings(
      phpVersion: '${phpJson['phpversion'] ?? ''}'.trim(),
      phpVersions: [
        for (final item in phpVersionsJson.whereType<Map>())
          BaotaPhpVersion.fromJson(Map<String, dynamic>.from(item)),
      ],
      indexFiles: indexFiles,
      runPath: '${runPathJson['runPath'] ?? '/'}'.trim().isEmpty
          ? '/'
          : '${runPathJson['runPath']}'.trim(),
      runDirs: rawDirs is List
          ? [for (final dir in rawDirs) '$dir']
          : const ['/'],
      perServerLimit: _int(limitJson['perserver']),
      perIpLimit: _int(limitJson['perip']),
      rateKb: _int(limitJson['limit_rate']),
      passwordEnabled: passwordEnabled,
      phpLoaded: phpLoaded,
      phpVersionsLoaded: phpVersionsLoaded,
      indexLoaded: indexLoaded,
      runPathLoaded: runPathLoaded,
      limitLoaded: limitLoaded,
      passwordLoaded: passwordLoaded,
    );
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }
}
