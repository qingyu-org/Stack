/// 宝塔站点扩展能力、备份与 ACME 证书的轻量 DTO。
///
/// 面板不同版本返回的字段差异较大，这里只保留界面真正使用的字段，并在
/// 解析时保持宽容：未知字段忽略，缺失字段按空值处理。
library;

class Baota301Status {
  const Baota301Status({
    this.domain = '',
    this.source = '',
    this.target = '',
    this.enabled = false,
  });

  final String domain;
  final String source;
  final String target;
  final bool enabled;

  factory Baota301Status.fromJson(Map<String, dynamic> json) {
    bool asBool(Object? value) =>
        value == true || value == 1 || '$value'.toLowerCase() == 'true';
    return Baota301Status(
      domain: '${json['domain'] ?? ''}'.trim(),
      source: '${json['src'] ?? ''}'.trim(),
      target: '${json['url'] ?? ''}'.trim(),
      enabled: asBool(json['status']),
    );
  }
}

class BaotaTlsProtocols {
  const BaotaTlsProtocols(this.values);

  final Map<String, bool> values;

  bool get isEmpty => values.isEmpty;

  static const _keys = ['TLSv1', 'TLSv1.1', 'TLSv1.2', 'TLSv1.3'];

  factory BaotaTlsProtocols.fromJson(Map<String, dynamic> json) {
    final source = json['msg'] is Map
        ? Map<String, dynamic>.from(json['msg'] as Map)
        : json;
    final values = <String, bool>{};
    for (final key in _keys) {
      final value = source[key];
      if (value == null) continue;
      values[key] =
          value == true || value == 1 || '$value'.toLowerCase() == 'true';
    }
    return BaotaTlsProtocols(values);
  }

  /// 从 `GetSSL` 的 `tls_versions` 字段回退读取（只读）。
  factory BaotaTlsProtocols.fromList(List<dynamic> versions) {
    final values = <String, bool>{};
    for (final item in versions) {
      final value = '$item'.trim();
      if (value.isEmpty) continue;
      values[value] = true;
    }
    return BaotaTlsProtocols(values);
  }
}

enum BaotaBackupKind { site, database, ftp, other }

class BaotaBackup {
  const BaotaBackup({
    required this.id,
    required this.name,
    required this.path,
    required this.size,
    required this.addTime,
    required this.kind,
    required this.targetName,
  });

  final String id;
  final String name;
  final String path;
  final String size;
  final String addTime;
  final BaotaBackupKind kind;

  /// 从备份文件名推断出的站点域名或数据库名。
  final String targetName;

  factory BaotaBackup.fromJson(Map<String, dynamic> json) {
    final name = '${json['name'] ?? ''}'.trim();
    final path = '${json['path'] ?? ''}'.trim();
    final rawType = '${json['type'] ?? json['types'] ?? ''}'.trim();
    final kind = _kindOf(rawType: rawType, name: name, path: path);
    return BaotaBackup(
      id: '${json['id'] ?? ''}',
      name: name,
      path: path,
      size: '${json['size'] ?? ''}'.trim(),
      addTime: '${json['addtime'] ?? json['add_time'] ?? ''}'.trim(),
      kind: kind,
      targetName: _targetNameOf(name),
    );
  }

  static BaotaBackupKind _kindOf({
    required String rawType,
    required String name,
    required String path,
  }) {
    final lowerPath = path.toLowerCase();
    if (lowerPath.contains('/backup/database/') ||
        lowerPath.contains('/backup/mysql/') ||
        lowerPath.contains('/backup/postgresql/')) {
      return BaotaBackupKind.database;
    }
    if (lowerPath.contains('/backup/site/') ||
        lowerPath.contains('/backup/website/')) {
      return BaotaBackupKind.site;
    }
    if (lowerPath.contains('/backup/ftp/')) return BaotaBackupKind.ftp;
    switch (rawType) {
      case '0':
        return BaotaBackupKind.site;
      case '1':
        return BaotaBackupKind.database;
      case '2':
        return BaotaBackupKind.ftp;
    }
    final lowerName = name.toLowerCase();
    if (lowerName.contains('.sql')) return BaotaBackupKind.database;
    if (lowerName.endsWith('.tar.gz') || lowerName.endsWith('.zip')) {
      return BaotaBackupKind.site;
    }
    return BaotaBackupKind.other;
  }

  static String _targetNameOf(String name) {
    var value = name.trim();
    const suffixes = [
      '.tar.gz',
      '.sql.zip',
      '.sql.gz',
      '.tar',
      '.zip',
      '.gz',
      '.sql',
      '.rar',
      '.7z',
    ];
    var stripped = true;
    while (stripped) {
      stripped = false;
      for (final suffix in suffixes) {
        if (value.toLowerCase().endsWith(suffix)) {
          value = value.substring(0, value.length - suffix.length);
          stripped = true;
          break;
        }
      }
    }
    final date = RegExp(r'_\d{4}[-_]?\d{2}[-_]?\d{2}$').firstMatch(value);
    if (date != null) value = value.substring(0, date.start);
    final stamp = RegExp(r'_\d{8,}$').firstMatch(value);
    if (stamp != null) value = value.substring(0, stamp.start);
    return value.trim();
  }
}

class BaotaAcmeOrder {
  const BaotaAcmeOrder({
    required this.index,
    required this.domains,
    required this.status,
    required this.authType,
    required this.createTime,
    required this.expires,
    this.siteName = '',
  });

  final String index;
  final List<String> domains;
  final String status;
  final String authType;
  final int createTime;
  final int expires;
  final String siteName;

  bool get isIssued =>
      status.toLowerCase() == 'valid' || status.toLowerCase() == 'issued';

  DateTime? get expiresAt => expires <= 0
      ? null
      : DateTime.fromMillisecondsSinceEpoch(expires * 1000);

  factory BaotaAcmeOrder.fromJson(Map<String, dynamic> json) {
    final rawDomains = json['domains'];
    final domains = rawDomains is List
        ? rawDomains.map((item) => '$item').toList(growable: false)
        : rawDomains is String && rawDomains.trim().isNotEmpty
        ? rawDomains
              .split(',')
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    return BaotaAcmeOrder(
      index: '${json['index'] ?? json['id'] ?? ''}',
      domains: domains,
      status: '${json['status'] ?? ''}',
      authType: '${json['auth_type'] ?? ''}',
      createTime: int.tryParse('${json['create_time'] ?? 0}') ?? 0,
      expires: int.tryParse('${json['expires'] ?? json['cert_timeout'] ?? 0}') ?? 0,
      siteName: '${json['siteName'] ?? json['site_name'] ?? ''}',
    );
  }
}

class BaotaAcmeApplyResult {
  const BaotaAcmeApplyResult({
    required this.index,
    required this.status,
    required this.domains,
  });

  final String index;
  final String status;
  final List<String> domains;

  factory BaotaAcmeApplyResult.fromJson(Map<String, dynamic> json) {
    final rawDomains = json['domains'];
    return BaotaAcmeApplyResult(
      index: '${json['index'] ?? ''}',
      status: '${json['status'] ?? ''}',
      domains: rawDomains is List
          ? rawDomains.map((item) => '$item').toList(growable: false)
          : const [],
    );
  }
}

/// 一键部署软件包。
class BaotaDeployPackage {
  const BaotaDeployPackage({
    required this.id,
    required this.name,
    required this.title,
    this.version = '',
    this.author = '',
    this.projectType = 'php',
  });

  final String id;

  /// 部署时传给 `SetupPackage` 的 `dname`。
  final String name;
  final String title;
  final String version;
  final String author;
  final String projectType;

  String get displayTitle => title.isNotEmpty ? title : name;

  factory BaotaDeployPackage.fromJson(Map<String, dynamic> json) {
    final type = '${json['project_type'] ?? json['type'] ?? 'php'}'.trim();
    return BaotaDeployPackage(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}'.trim(),
      title: '${json['title'] ?? ''}'.trim(),
      version: '${json['version'] ?? ''}'.trim(),
      author: '${json['author'] ?? ''}'.trim(),
      projectType: type.isEmpty ? 'php' : type,
    );
  }

  static List<BaotaDeployPackage> listFromJson(Object? value) {
    if (value is Map) {
      final raw = value['list'] ?? value['data'] ?? value['items'];
      if (raw is List) {
        return [
          for (final item in raw)
            if (item is Map)
              BaotaDeployPackage.fromJson(Map<String, dynamic>.from(item)),
        ];
      }
      return const [];
    }
    if (value is List) {
      return [
        for (final item in value)
          if (item is Map)
            BaotaDeployPackage.fromJson(Map<String, dynamic>.from(item)),
      ];
    }
    return const [];
  }
}

/// 一键部署结果。安装向导类应用会返回空 `successUrl`。
class BaotaDeployResult {
  const BaotaDeployResult({this.successUrl = '', this.message = ''});

  final String successUrl;
  final String message;

  factory BaotaDeployResult.fromJson(Object? value) {
    if (value is! Map) return const BaotaDeployResult();
    final msg = value['msg'];
    if (msg is Map) {
      return BaotaDeployResult(
        successUrl: '${msg['success_url'] ?? ''}',
        message: '${msg['message'] ?? ''}',
      );
    }
    return BaotaDeployResult(message: '${msg ?? ''}');
  }
}

/// SSL DNS API 密钥配置（`/ssl/dnsapi/get_dns_data` 的 `data`）。
class BaotaDnsConfig {
  const BaotaDnsConfig({
    required this.id,
    required this.ps,
    this.dnsName = '',
    this.dnsType = '',
  });

  final String id;
  final String ps;
  final String dnsName;
  final String dnsType;

  String get displayName => ps.isNotEmpty ? ps : dnsName;

  factory BaotaDnsConfig.fromJson(Map<String, dynamic> json) {
    return BaotaDnsConfig(
      id: '${json['id'] ?? ''}',
      ps: '${json['ps'] ?? json['remark'] ?? ''}'.trim(),
      dnsName: '${json['dns_name'] ?? json['dnsName'] ?? ''}'.trim(),
      dnsType: '${json['dns_type'] ?? json['type'] ?? ''}'.trim(),
    );
  }
}

/// 面板支持的 DNS 服务商（`add_data`）。
class BaotaDnsProvider {
  const BaotaDnsProvider({
    required this.id,
    required this.name,
    this.params = const [],
  });

  final String id;
  final String name;
  final List<String> params;

  factory BaotaDnsProvider.fromJson(Map<String, dynamic> json) {
    final raw = json['params'];
    return BaotaDnsProvider(
      id: '${json['id'] ?? ''}'.trim(),
      name: '${json['name'] ?? ''}'.trim(),
      params: raw is List
          ? [
              for (final item in raw)
                if ('$item'.trim().isNotEmpty) '$item'.trim(),
            ]
          : const [],
    );
  }
}

/// DNS 密钥配置与可选服务商。
class BaotaDnsCatalog {
  const BaotaDnsCatalog({
    this.configs = const [],
    this.providers = const [],
  });

  final List<BaotaDnsConfig> configs;
  final List<BaotaDnsProvider> providers;

  factory BaotaDnsCatalog.fromJson(Object? value) {
    if (value is! Map) return const BaotaDnsCatalog();
    final configs = value['data'] ?? value['list'];
    final providers = value['add_data'] ?? value['providers'];
    return BaotaDnsCatalog(
      configs: configs is List
          ? [
              for (final item in configs)
                if (item is Map)
                  BaotaDnsConfig.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      providers: providers is List
          ? [
              for (final item in providers)
                if (item is Map)
                  BaotaDnsProvider.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }
}

/// 面板后台任务队列（`/task?action=get_task_lists`）。
class BaotaBackgroundTask {
  const BaotaBackgroundTask({
    required this.id,
    required this.name,
    this.status = '',
    this.progress,
    this.message = '',
    this.addTime = '',
  });

  final String id;
  final String name;
  final String status;

  /// 进度百分比（0-100）；面板未返回时为 `null`。
  final int? progress;
  final String message;
  final String addTime;

  bool get isRunning {
    final text = status.toLowerCase();
    return text.contains('run') ||
        text.contains('process') ||
        text.contains('doing') ||
        text == '1';
  }

  factory BaotaBackgroundTask.fromJson(Map<String, dynamic> json) {
    final rawProgress = json['progress'] ?? json['speed'] ?? json['percent'];
    int? progress;
    if (rawProgress is num) {
      progress = rawProgress.round();
    } else if (rawProgress is String) {
      progress = int.tryParse(rawProgress.replaceAll('%', '').trim());
    }
    return BaotaBackgroundTask(
      id: '${json['id'] ?? json['task_id'] ?? ''}',
      name: '${json['name'] ?? json['task_name'] ?? json['title'] ?? json['action'] ?? ''}'
          .trim(),
      status: '${json['status'] ?? json['state'] ?? ''}'.trim(),
      progress: progress,
      message: '${json['msg'] ?? json['message'] ?? json['ps'] ?? ''}'.trim(),
      addTime: '${json['addtime'] ?? json['add_time'] ?? json['time'] ?? ''}'
          .trim(),
    );
  }

  static List<BaotaBackgroundTask> listFromJson(Object? value) {
    Object? raw = value;
    if (raw is Map) {
      raw = raw['data'] ?? raw['list'] ?? raw['items'] ?? raw['tasks'] ?? raw['msg'];
    }
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          BaotaBackgroundTask.fromJson(Map<String, dynamic>.from(item)),
    ];
  }
}

/// 面板已安装/可用的 JDK。
class BaotaJdk {
  const BaotaJdk({
    required this.name,
    required this.path,
    this.isCurrent = false,
  });

  final String name;

  /// `java` 可执行文件完整路径，如 `/www/server/java/jdk-17/bin/java`。
  final String path;
  final bool isCurrent;

  bool get isInstalled => path.trim().isNotEmpty;

  String get homePath =>
      path.replaceFirst(RegExp(r'/bin/java$'), '').trim();

  factory BaotaJdk.fromJson(Map<String, dynamic> json) {
    final rawCurrent = json['is_current'];
    return BaotaJdk(
      name: '${json['name'] ?? ''}'.trim(),
      path: '${json['path'] ?? ''}'.trim(),
      isCurrent:
          rawCurrent == true ||
          rawCurrent == 1 ||
          '$rawCurrent'.toLowerCase() == 'true',
    );
  }

  static List<BaotaJdk> listFromJson(Object? value) {
    Object? raw = value;
    if (raw is Map) {
      raw = raw['data'] ?? raw['jdk_info'] ?? raw['msg'];
      if (raw is Map) raw = raw['jdk_info'];
    }
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          BaotaJdk.fromJson(Map<String, dynamic>.from(item)),
    ];
  }
}

/// Java（Spring Boot / Tomcat）项目。
class BaotaJavaProject {
  const BaotaJavaProject({
    required this.name,
    this.projectType = '',
    this.port = '',
    this.pid = '',
    this.path = '',
    this.javaVersion = '',
    this.domain = '',
    this.running,
  });

  final String name;
  final String projectType;
  final String port;
  final String pid;
  final String path;
  final String javaVersion;
  final String domain;

  /// 三态运行状态：未知时保持 `null`。
  final bool? running;

  factory BaotaJavaProject.fromJson(Map<String, dynamic> json) {
    final rawStatus = json['status'] ?? json['running'] ?? json['state'];
    return BaotaJavaProject(
      name: '${json['name'] ?? json['project_name'] ?? ''}'.trim(),
      projectType:
          '${json['project_type'] ?? json['type'] ?? json['model_name'] ?? ''}'
              .trim(),
      port: '${json['port'] ?? json['project_port'] ?? ''}'.trim(),
      pid: '${json['pid'] ?? ''}'.trim(),
      path: '${json['path'] ?? json['project_path'] ?? ''}'.trim(),
      javaVersion: '${json['java_version'] ?? json['jdk'] ?? ''}'.trim(),
      domain: '${json['domain'] ?? json['domains'] ?? ''}'.trim(),
      running: _runningState(rawStatus),
    );
  }

  static bool? _runningState(Object? value) {
    if (value == null) return null;
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = '$value'.trim().toLowerCase();
    if (text.isEmpty) return null;
    if (text == '1' || text == 'true' || text.contains('running')) return true;
    if (text == '0' ||
        text == 'false' ||
        text.contains('stop') ||
        text.contains('exited')) {
      return false;
    }
    return null;
  }

  static List<BaotaJavaProject> listFromJson(Object? value) {
    Object? raw = value;
    if (raw is Map) {
      raw = raw['data'] ?? raw['list'] ?? raw['items'] ?? raw['msg'];
    }
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) BaotaJavaProject.fromJson(Map<String, dynamic>.from(item)),
    ];
  }
}

