import 'baota_parsing.dart';

/// 宝塔站点。
class BaotaSite {
  const BaotaSite({
    required this.id,
    required this.name,
    this.path = '',
    this.status = '',
    this.remark = '',
    this.type = '',
  });

  final String id;
  final String name;
  final String path;

  /// 面板原样返回的状态，常见为 `1` / `0` 或 `running` / `stopped`。
  final String status;
  final String remark;
  final String type;

  bool get isRunning {
    final normalized = status.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    if (normalized == '1' || normalized == 'true') return true;
    return normalized.contains('running') || normalized.contains('start');
  }

  factory BaotaSite.fromJson(Map<String, dynamic> json) {
    return BaotaSite(
      id: baotaFirstString(json, ['id', 'site_id', 'siteId']),
      name: baotaFirstString(json, ['name', 'site_name', 'siteName']),
      path: baotaFirstString(json, ['path', 'sitePath']),
      status: baotaFirstString(json, ['status', 'state']),
      remark: baotaFirstString(json, ['ps', 'remark', 'description']),
      type: baotaFirstString(json, ['type', 'project_type', 'projectType']),
    );
  }

  static List<BaotaSite> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaSite.fromJson(item),
  ];
}

class BaotaDatabase {
  const BaotaDatabase({
    required this.id,
    required this.name,
    this.username = '',
    this.type = '',
    this.remark = '',
  });

  final String id;
  final String name;
  final String username;
  final String type;
  final String remark;

  factory BaotaDatabase.fromJson(Map<String, dynamic> json) {
    return BaotaDatabase(
      id: baotaFirstString(json, ['id', 'database_id']),
      name: baotaFirstString(json, ['name', 'database_name']),
      username: baotaFirstString(json, ['username', 'user']),
      type: baotaFirstString(json, ['type', 'db_type']),
      remark: baotaFirstString(json, ['ps', 'remark', 'description']),
    );
  }

  static List<BaotaDatabase> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaDatabase.fromJson(item),
  ];
}

class BaotaCronJob {
  const BaotaCronJob({
    required this.id,
    required this.name,
    this.type = '',
    this.status = '',
    this.period = '',
    this.remark = '',
  });

  final String id;
  final String name;
  final String type;
  final String status;
  final String period;
  final String remark;

  bool get isEnabled {
    final normalized = status.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    if (normalized == '1' || normalized == 'true') return true;
    return normalized.contains('running') || normalized.contains('enable');
  }

  factory BaotaCronJob.fromJson(Map<String, dynamic> json) {
    final minute = baotaString(json['minute']);
    final hour = baotaString(json['hour']);
    final where1 = baotaString(json['where1']);
    final period = [
      if (hour.isNotEmpty) hour,
      if (minute.isNotEmpty) minute,
    ].join(':');
    return BaotaCronJob(
      id: baotaFirstString(json, ['id', 'cron_id']),
      name: baotaFirstString(json, ['name', 'cron_name']),
      type: baotaFirstString(json, ['type', 'cron_type']),
      status: baotaFirstString(json, ['status', 'state']),
      period: period.isNotEmpty ? period : where1,
      remark: baotaFirstString(json, ['ps', 'remark', 'description']),
    );
  }

  static List<BaotaCronJob> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaCronJob.fromJson(item),
  ];
}

class BaotaDockerContainer {
  const BaotaDockerContainer({
    required this.id,
    required this.name,
    this.image = '',
    this.state = '',
    this.status = '',
    this.ports = const [],
  });

  final String id;
  final String name;
  final String image;
  final String state;
  final String status;
  final List<String> ports;

  bool get isRunning =>
      state.toLowerCase() == 'running' || status.toLowerCase().contains('up');

  bool get isPaused => state.toLowerCase() == 'paused';

  factory BaotaDockerContainer.fromJson(Map<String, dynamic> json) {
    final rawPorts = json['ports'] ?? json['port'];
    return BaotaDockerContainer(
      id: baotaFirstString(json, ['id', 'container_id', 'containerId']),
      name: baotaFirstString(json, ['name', 'container_name']),
      image: baotaFirstString(json, ['image', 'image_name']),
      state: baotaFirstString(json, ['state', 'status']),
      status: baotaFirstString(json, ['status', 'state']),
      ports: rawPorts is List
          ? [for (final port in rawPorts) baotaString(port)]
          : rawPorts is String && rawPorts.isNotEmpty
          ? [rawPorts]
          : const [],
    );
  }

  static List<BaotaDockerContainer> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value))
      BaotaDockerContainer.fromJson(item),
  ];
}
