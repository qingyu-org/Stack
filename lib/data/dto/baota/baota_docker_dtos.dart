import 'baota_parsing.dart';

/// 宝塔 Docker 容器的可编辑配置。
///
/// 创建和编辑使用同一份表单数据；宝塔的创建接口用裸字段，编辑接口用
/// `new_` 前缀，而且端口字段在编辑时是单数 `new_port`。这些差异集中在
/// [toCreatePayload] / [toUpdatePayload] 里，界面只面对统一模型。
class BaotaDockerContainerConfig {
  const BaotaDockerContainerConfig({
    this.id = '',
    this.name = '',
    this.image = '',
    this.ports = const {},
    this.network = 'bridge',
    this.ipAddress = '',
    this.command = '',
    this.entrypoint = '',
    this.environment = '',
    this.labels = '',
    this.volumes = '',
    this.restartPolicy = 'unless-stopped',
    this.cpuQuota = 0,
    this.memoryLimit = '',
    this.memoryReservation = '',
    this.publishAllPorts = false,
    this.autoRemove = false,
    this.privileged = false,
    this.tty = false,
    this.stdinOpen = false,
    this.remark = '',
    this.fromCompose = false,
    this.hasRestrictedPortBindings = false,
    this.state = '',
    this.startedAt = '',
    this.createdAt = '',
    this.restartCount = 0,
  });

  final String id;
  final String name;
  final String image;

  /// `容器端口/协议 -> 主机端口`，例如 `80/tcp -> 8080`。
  final Map<String, String> ports;
  final String network;
  final String ipAddress;
  final String command;
  final String entrypoint;

  /// 每行一个 `KEY=VALUE`。
  final String environment;
  final String labels;

  /// 每行一个 `主机路径:容器路径[:ro|rw]`。
  final String volumes;
  final String restartPolicy;
  final double cpuQuota;

  /// 允许 `512MB` / `1G` 这类面板可识别的写法；空表示不限制。
  final String memoryLimit;
  final String memoryReservation;
  final bool publishAllPorts;
  final bool autoRemove;
  final bool privileged;
  final bool tty;
  final bool stdinOpen;
  final String remark;

  /// Compose 创建的容器由面板接管，官方界面也不允许直接编辑。
  final bool fromCompose;

  /// 端口绑定了特定主机 IP（如 127.0.0.1）。面板编辑接口没有绑定 IP
  /// 字段，保存会退化成监听所有网卡，因此界面应阻止这类更新。
  final bool hasRestrictedPortBindings;

  /// inspect 中的实时状态：`running` / `exited` / `paused` 等。
  final String state;

  /// 容器最近一次启动时间（inspect `State.StartedAt`，RFC3339）。
  final String startedAt;

  /// 容器创建时间（inspect `Created`）。
  final String createdAt;

  /// Docker 记录的重启次数。
  final int restartCount;

  /// 启动时间距离现在多久；无法解析时返回空字符串。
  String get uptimeLabel {
    final started = DateTime.tryParse(startedAt);
    if (started == null || state != 'running') return '';
    final diff = DateTime.now().difference(started.toLocal());
    if (diff.isNegative) return '';
    if (diff.inDays > 0) return '${diff.inDays}d ${diff.inHours % 24}h';
    if (diff.inHours > 0) return '${diff.inHours}h ${diff.inMinutes % 60}m';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m';
    return '${diff.inSeconds}s';
  }

  BaotaDockerContainerConfig copyWith({
    String? id,
    String? name,
    String? image,
    Map<String, String>? ports,
    String? network,
    String? ipAddress,
    String? command,
    String? entrypoint,
    String? environment,
    String? labels,
    String? volumes,
    String? restartPolicy,
    double? cpuQuota,
    String? memoryLimit,
    String? memoryReservation,
    bool? publishAllPorts,
    bool? autoRemove,
    bool? privileged,
    bool? tty,
    bool? stdinOpen,
    String? remark,
    bool? fromCompose,
    bool? hasRestrictedPortBindings,
    String? state,
    String? startedAt,
    String? createdAt,
    int? restartCount,
  }) {
    return BaotaDockerContainerConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      image: image ?? this.image,
      ports: ports ?? this.ports,
      network: network ?? this.network,
      ipAddress: ipAddress ?? this.ipAddress,
      command: command ?? this.command,
      entrypoint: entrypoint ?? this.entrypoint,
      environment: environment ?? this.environment,
      labels: labels ?? this.labels,
      volumes: volumes ?? this.volumes,
      restartPolicy: restartPolicy ?? this.restartPolicy,
      cpuQuota: cpuQuota ?? this.cpuQuota,
      memoryLimit: memoryLimit ?? this.memoryLimit,
      memoryReservation: memoryReservation ?? this.memoryReservation,
      publishAllPorts: publishAllPorts ?? this.publishAllPorts,
      autoRemove: autoRemove ?? this.autoRemove,
      privileged: privileged ?? this.privileged,
      tty: tty ?? this.tty,
      stdinOpen: stdinOpen ?? this.stdinOpen,
      remark: remark ?? this.remark,
      fromCompose: fromCompose ?? this.fromCompose,
      hasRestrictedPortBindings:
          hasRestrictedPortBindings ?? this.hasRestrictedPortBindings,
      state: state ?? this.state,
      startedAt: startedAt ?? this.startedAt,
      createdAt: createdAt ?? this.createdAt,
      restartCount: restartCount ?? this.restartCount,
    );
  }

  /// POST /btdocker/container/run 的 `data` 字段。
  Map<String, Object?> toCreatePayload() {
    return {
      'name': name,
      'image': image,
      'publish_all_ports': _flag(publishAllPorts),
      'ports': _payloadPorts(ports),
      'network': network,
      'ip_address': ipAddress,
      'command': command,
      'entrypoint': entrypoint,
      'auto_remove': _flag(autoRemove),
      'privileged': _flag(privileged),
      'tty': _flag(tty),
      'stdin_open': _flag(stdinOpen),
      'restart_policy': _restartPolicy(restartPolicy),
      'mem_reservation': _memory(memoryReservation),
      'cpu_quota': cpuQuota,
      'mem_limit': _memory(memoryLimit),
      'labels': labels.trim(),
      'environment': environment.trim(),
      'remark': remark.trim(),
      'volumes': _payloadVolumes(volumes),
    };
  }

  /// POST /btdocker/container/upgrade_container 的 `data` 字段。
  Map<String, Object?> toUpdatePayload() {
    return {
      'id': id,
      'new_name': name,
      'new_image': image,
      'new_publish_all_ports': _flag(publishAllPorts),
      'new_port': _payloadPorts(ports),
      'new_network': network,
      'new_ip_address': ipAddress,
      'new_command': command,
      'new_entrypoint': entrypoint,
      'new_auto_remove': _flag(autoRemove),
      'new_privileged': _flag(privileged),
      'new_tty': _flag(tty),
      'new_stdin_open': _flag(stdinOpen),
      'new_restart_policy': _restartPolicy(restartPolicy),
      'new_mem_reservation': _memory(memoryReservation),
      'new_cpu_quota': cpuQuota,
      'new_mem_limit': _memory(memoryLimit),
      'new_labels': labels.trim(),
      'new_environment': environment.trim(),
      'new_volumes': _payloadVolumes(volumes),
    };
  }

  /// 从 `/btdocker/container/get_container_info` 的 inspect JSON 还原表单。
  factory BaotaDockerContainerConfig.fromInspect(Map<String, dynamic> json) {
    final config = json['Config'] is Map
        ? Map<String, dynamic>.from(json['Config'] as Map)
        : const <String, dynamic>{};
    final host = json['HostConfig'] is Map
        ? Map<String, dynamic>.from(json['HostConfig'] as Map)
        : const <String, dynamic>{};
    final networkSettings = json['NetworkSettings'] is Map
        ? Map<String, dynamic>.from(json['NetworkSettings'] as Map)
        : const <String, dynamic>{};
    final networks = networkSettings['Networks'] is Map
        ? Map<String, dynamic>.from(networkSettings['Networks'] as Map)
        : const <String, dynamic>{};
    final networkName = networks.keys.isEmpty
        ? 'bridge'
        : networks.keys.first.toString();
    final networkValue = networks[networkName];
    final networkIp = networkValue is Map
        ? baotaString(networkValue['IPAddress'])
        : '';

    final restart = host['RestartPolicy'] is Map
        ? Map<String, dynamic>.from(host['RestartPolicy'] as Map)
        : const <String, dynamic>{};
    final memoryBytes = baotaInt(host['Memory']) ?? 0;
    final cpuQuota = baotaInt(host['CpuQuota']) ?? 0;

    final state = json['State'] is Map
        ? Map<String, dynamic>.from(json['State'] as Map)
        : const <String, dynamic>{};

    final labels = config['Labels'] is Map
        ? Map<String, dynamic>.from(config['Labels'] as Map)
        : const <String, dynamic>{};
    final fromCompose =
        json['from_compose'] == 1 ||
        labels.containsKey('com.docker.compose.project');

    return BaotaDockerContainerConfig(
      id: baotaFirstString(json, ['Id', 'id', 'container_id']),
      name: baotaFirstString(json, ['Name', 'name']).replaceFirst('/', ''),
      image: baotaFirstString(config, ['Image', 'image']),
      ports: formatPortLines(networkSettings['Ports']),
      network: networkName,
      ipAddress: networkIp,
      command: _commandText(config['Cmd']),
      entrypoint: _commandText(config['Entrypoint']),
      environment: _lineText(config['Env']),
      labels: labels.entries
          .map((entry) => '${entry.key}=${entry.value}')
          .join('\n'),
      volumes: _volumeLines(host['Binds'], json['Mounts']),
      restartPolicy: _restartName(restart),
      cpuQuota: cpuQuota <= 0 ? 0 : cpuQuota / 100000,
      memoryLimit: memoryBytes <= 0
          ? ''
          : '${(memoryBytes / (1024 * 1024)).round()}MB',
      memoryReservation: (baotaInt(host['MemoryReservation']) ?? 0) <= 0
          ? ''
          : '${((baotaInt(host['MemoryReservation']) ?? 0) / (1024 * 1024)).round()}MB',
      publishAllPorts: host['PublishAllPorts'] == true,
      autoRemove: host['AutoRemove'] == true,
      privileged: host['Privileged'] == true,
      tty: config['Tty'] == true,
      stdinOpen: config['OpenStdin'] == true,
      fromCompose: fromCompose,
      hasRestrictedPortBindings: detectRestrictedPortBindings(
        networkSettings['Ports'],
      ),
      state: baotaString(state['Status']),
      startedAt: baotaString(state['StartedAt']),
      createdAt: baotaString(json['Created']),
      restartCount: baotaInt(state['RestartCount']) ?? 0,
    );
  }

  static String _flag(bool value) => value ? '1' : '0';

  static String _memory(String value) {
    final text = value.trim();
    return text.isEmpty ? '0' : text;
  }

  static Map<String, Object?> _payloadPorts(Map<String, String> ports) {
    final result = <String, Object?>{};
    for (final entry in ports.entries) {
      final container = entry.key.trim();
      final host = entry.value.trim();
      if (container.isEmpty || host.isEmpty) continue;
      result[container.contains('/') ? container : '$container/tcp'] = host;
    }
    return result;
  }

  static Map<String, Object?> _payloadVolumes(String lines) {
    final result = <String, Object?>{};
    for (final raw in lines.split('\n')) {
      final parsed = _parseVolumeLine(raw);
      if (parsed == null) continue;
      result[parsed.source] = {'bind': parsed.target, 'mode': parsed.mode};
    }
    return result;
  }

  /// 解析 `主机路径或卷名:容器路径[:ro|rw]`。
  ///
  /// 从右往左拆，兼容 Windows 盘符（`C:\data:/app`）以及路径本身带
  /// 冒号的场景；容器路径不允许包含冒号，因此最后一段一定是容器路径，
  /// 若有可识别的挂载模式则先去掉。
  static ({String source, String target, String mode})? _parseVolumeLine(
    String raw,
  ) {
    var line = raw.trim();
    if (line.isEmpty) return null;
    var mode = 'rw';
    final modeSplit = line.lastIndexOf(':');
    if (modeSplit > 0) {
      final tail = line.substring(modeSplit + 1).trim();
      if (_isVolumeMode(tail)) {
        mode = tail;
        line = line.substring(0, modeSplit);
      }
    }
    final split = line.lastIndexOf(':');
    if (split <= 0 || split >= line.length - 1) return null;
    final source = line.substring(0, split).trim();
    final target = line.substring(split + 1).trim();
    if (source.isEmpty || target.isEmpty) return null;
    return (source: source, target: target, mode: mode);
  }

  static bool _isVolumeMode(String value) {
    if (value.isEmpty) return false;
    const modes = {
      'ro',
      'rw',
      'z',
      'Z',
      'shared',
      'rshared',
      'slave',
      'rslave',
      'private',
      'rprivate',
      'cached',
      'delegated',
      'consistent',
    };
    return value.split(',').every((part) => modes.contains(part.trim()));
  }

  /// 优先使用 `HostConfig.Binds`，再补上命名卷/未出现在 Binds 里的
  /// `Mounts`，避免编辑时只显示绑定挂载而丢掉命名卷。
  static String _volumeLines(Object? binds, Object? mounts) {
    final lines = <String>[];
    final targets = <String>{};

    void add(String source, String target, String mode) {
      final host = source.trim();
      final container = target.trim();
      if (host.isEmpty || container.isEmpty || !targets.add(container)) {
        return;
      }
      lines.add('$host:$container:${mode.isEmpty ? 'rw' : mode}');
    }

    if (binds is List) {
      for (final raw in binds) {
        final parsed = _parseVolumeLine(raw.toString());
        if (parsed == null) continue;
        add(parsed.source, parsed.target, parsed.mode);
      }
    }
    if (mounts is List) {
      for (final raw in mounts) {
        if (raw is! Map) continue;
        final mount = Map<String, dynamic>.from(raw);
        final type = baotaString(mount['Type']).toLowerCase();
        final destination = baotaString(mount['Destination']);
        final source = type == 'volume'
            ? baotaString(mount['Name'])
            : baotaString(mount['Source']);
        add(source, destination, mount['RW'] == false ? 'ro' : 'rw');
      }
    }
    return lines.join('\n');
  }

  static Map<String, Object?> _restartPolicy(String name) {
    final normalized = name.trim().isEmpty ? 'no' : name.trim();
    if (normalized == 'on-failure') {
      return {'Name': normalized, 'MaximumRetryCount': 5};
    }
    return {'Name': normalized};
  }

  static String _restartName(Map<String, dynamic> json) {
    final name = baotaString(json['Name'], 'no');
    final retry = baotaInt(json['MaximumRetryCount']) ?? 0;
    if (name == 'on-failure' && retry > 0) return 'on-failure';
    return name.isEmpty ? 'no' : name;
  }

  static String _commandText(Object? value) {
    if (value is List) {
      return value.map((item) => item.toString()).join(' ').trim();
    }
    return baotaString(value).trim();
  }

  static String _lineText(Object? value) {
    if (value is List) {
      return value.map((item) => item.toString()).join('\n').trim();
    }
    return baotaString(value).trim();
  }

  /// inspect 中是否存在绑定到特定网卡地址的端口。`0.0.0.0`、`::`
  /// 和空地址都表示监听所有网卡，不算受限绑定。
  static bool detectRestrictedPortBindings(Object? raw) {
    if (raw is! Map) return false;
    for (final binding in raw.values) {
      if (binding is! List) continue;
      for (final item in binding) {
        if (item is! Map) continue;
        final ip = baotaString(item['HostIp']).trim();
        if (ip.isEmpty || ip == '0.0.0.0' || ip == '::' || ip == '[::]') {
          continue;
        }
        return true;
      }
    }
    return false;
  }

  /// 把 inspect 的端口映射还原成每行 `主机端口:容器端口` 的表单文本。
  static Map<String, String> formatPortLines(Object? raw) {
    if (raw is! Map) return const {};
    final result = <String, String>{};
    for (final entry in raw.entries) {
      final container = entry.key.toString();
      final binding = entry.value;
      if (binding is List && binding.isNotEmpty) {
        final first = binding.first;
        if (first is Map) {
          final hostPort = baotaString(first['HostPort']);
          if (hostPort.isNotEmpty) result[container] = hostPort;
          continue;
        }
      }
      if (binding is String && binding.isNotEmpty) {
        result[container] = binding;
      }
    }
    return result;
  }
}

/// Docker 镜像（`/btdocker/image/image_list`）。
class BaotaDockerImage {
  const BaotaDockerImage({
    required this.id,
    required this.name,
    required this.tag,
    this.sizeBytes = 0,
    this.used = false,
  });

  final String id;
  final String name;
  final String tag;
  final int sizeBytes;
  final bool used;

  String get reference => tag.isEmpty || name.endsWith(':$tag')
      ? name
      : '$name:$tag';

  factory BaotaDockerImage.fromJson(Map<String, dynamic> json) {
    final rawName = baotaString(json['name'] ?? json['repository']);
    final rawTag = baotaString(json['tag'] ?? json['Tag']);
    var name = rawName;
    var tag = rawTag;
    if (tag.isEmpty && name.contains(':')) {
      final index = name.lastIndexOf(':');
      final candidate = name.substring(index + 1);
      if (!candidate.contains('/')) {
        tag = candidate;
        name = name.substring(0, index);
      }
    }
    return BaotaDockerImage(
      id: baotaString(json['id'] ?? json['Id']),
      name: name,
      tag: tag,
      sizeBytes: baotaInt(json['size'] ?? json['Size']) ?? 0,
      used: baotaBool(json['used']) ?? false,
    );
  }

  static List<BaotaDockerImage> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaDockerImage.fromJson(item),
  ];
}

/// Docker 数据卷（`/btdocker/volume/get_volume_list`）。
class BaotaDockerVolume {
  const BaotaDockerVolume({
    required this.name,
    this.driver = '',
    this.mountpoint = '',
  });

  final String name;
  final String driver;
  final String mountpoint;

  factory BaotaDockerVolume.fromJson(Map<String, dynamic> json) {
    return BaotaDockerVolume(
      name: baotaString(json['name'] ?? json['Name']),
      driver: baotaString(json['driver'] ?? json['Driver']),
      mountpoint: baotaString(json['mountpoint'] ?? json['Mountpoint']),
    );
  }

  static List<BaotaDockerVolume> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaDockerVolume.fromJson(item),
  ];
}

/// Docker 网络（`/btdocker/network/get_host_network`）。
class BaotaDockerNetwork {
  const BaotaDockerNetwork({
    required this.name,
    this.driver = '',
    this.id = '',
  });

  final String name;
  final String driver;
  final String id;

  factory BaotaDockerNetwork.fromJson(Map<String, dynamic> json) {
    return BaotaDockerNetwork(
      name: baotaString(json['name'] ?? json['Name']),
      driver: baotaString(json['driver'] ?? json['Driver']),
      id: baotaString(json['id'] ?? json['Id']),
    );
  }

  static List<BaotaDockerNetwork> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value))
      BaotaDockerNetwork.fromJson(item),
  ];
}

/// Docker Compose 项目（`/btdocker/project/get_project_list`）。
class BaotaDockerProject {
  const BaotaDockerProject({
    required this.id,
    required this.name,
    this.templateId = '',
    this.remark = '',
    this.runStatus = '',
    this.createdAt = 0,
  });

  final String id;
  final String name;
  final String templateId;
  final String remark;

  /// Compose 项目的运行状态：`running` / `exited` 等。
  final String runStatus;

  /// 创建时间（秒级时间戳），0 表示未知。
  final int createdAt;

  bool? get isRunning {
    final value = runStatus.trim().toLowerCase();
    if (value.isEmpty) return null;
    if (value == 'running' || value == 'up') return true;
    if (value == 'exited' || value == 'stopped' || value == 'down') {
      return false;
    }
    return null;
  }

  factory BaotaDockerProject.fromJson(Map<String, dynamic> json) {
    return BaotaDockerProject(
      id: baotaString(json['id']),
      name: baotaString(json['server_name'] ?? json['name']),
      templateId: baotaString(json['template_id']),
      remark: baotaString(json['remark'] ?? json['ps']),
      runStatus: baotaString(json['run_status']),
      createdAt: baotaInt(json['time']) ?? 0,
    );
  }

  static List<BaotaDockerProject> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value))
      BaotaDockerProject.fromJson(item),
  ];
}

/// Docker 应用商店中的一个应用定义。
class BaotaDockerApp {
  const BaotaDockerApp({
    required this.name,
    required this.title,
    this.type = '',
    this.versions = const [],
    this.env = const [],
    this.fields = const [],
    this.depends = const [],
  });

  final String name;
  final String title;
  final String type;
  final List<BaotaDockerAppVersion> versions;
  final List<BaotaDockerAppParam> env;
  final List<BaotaDockerAppParam> fields;
  final List<String> depends;

  String get displayTitle => title.isNotEmpty ? title : name;

  factory BaotaDockerApp.fromJson(Map<String, dynamic> json) {
    final rawVersions = json['appversion'];
    final versions = <BaotaDockerAppVersion>[];
    if (rawVersions is List) {
      for (final item in rawVersions) {
        if (item is Map) {
          final version = BaotaDockerAppVersion.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (version.major.isNotEmpty) versions.add(version);
        }
      }
    }
    final rawDepend = json['depend'];
    final depends = <String>[];
    if (rawDepend is List) {
      for (final item in rawDepend) {
        if (item is! Map) continue;
        final rawNames = item['appname'];
        if (rawNames is List) {
          for (final name in rawNames) {
            final text = '$name'.trim();
            if (text.isNotEmpty) depends.add(text);
          }
        } else {
          final text = '$rawNames'.trim();
          if (text.isNotEmpty) depends.add(text);
        }
      }
    }
    return BaotaDockerApp(
      name: baotaString(json['appname'] ?? json['name']),
      title: baotaString(json['apptitle'] ?? json['title']),
      type: baotaString(json['apptype'] ?? json['type']),
      versions: versions,
      env: _params(json['env'], keyField: 'key', labelField: 'desc'),
      fields: _params(json['field'], keyField: 'attr', labelField: 'name'),
      depends: depends,
    );
  }

  static List<BaotaDockerAppParam> _params(
    Object? raw, {
    required String keyField,
    required String labelField,
  }) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          BaotaDockerAppParam.fromJson(
            Map<String, dynamic>.from(item),
            keyField: keyField,
            labelField: labelField,
          ),
    ];
  }

  static List<BaotaDockerApp> listFromJson(Object? value) {
    Object? raw = value;
    if (raw is Map) {
      raw = raw['data'] ?? raw['list'] ?? raw['apps'] ?? raw['msg'];
    }
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          BaotaDockerApp.fromJson(Map<String, dynamic>.from(item)),
    ];
  }
}

class BaotaDockerAppVersion {
  const BaotaDockerAppVersion({
    required this.major,
    this.minors = const [],
  });

  final String major;
  final List<String> minors;

  factory BaotaDockerAppVersion.fromJson(Map<String, dynamic> json) {
    final rawMinors = json['s_version'];
    return BaotaDockerAppVersion(
      major: baotaString(json['m_version'] ?? json['major']).trim(),
      minors: rawMinors is List
          ? [
              for (final item in rawMinors)
                if ('$item'.trim().isNotEmpty) '$item'.trim(),
            ]
          : const [],
    );
  }
}

class BaotaDockerAppParam {
  const BaotaDockerAppParam({
    required this.key,
    required this.label,
    this.type = 'string',
    this.defaultValue = '',
  });

  final String key;
  final String label;
  final String type;
  final String defaultValue;

  bool get isCheckbox =>
      type.toLowerCase() == 'checkbox' || defaultValue == 'true';
  bool get isPassword => type.toLowerCase().contains('password');
  bool get isPort => type.toLowerCase().contains('port');
  bool get isTextarea => type.toLowerCase() == 'textarea';

  factory BaotaDockerAppParam.fromJson(
    Map<String, dynamic> json, {
    required String keyField,
    required String labelField,
  }) {
    final rawDefault = json['default'] ?? json['default_value'] ?? '';
    return BaotaDockerAppParam(
      key: baotaString(json[keyField]).trim(),
      label: baotaString(json[labelField]).trim(),
      type: baotaString(json['type'] ?? 'string').trim(),
      defaultValue: rawDefault is bool
          ? (rawDefault ? 'true' : 'false')
          : baotaString(rawDefault).trim(),
    );
  }
}

/// Compose 编排模板（面板 `templates` 表）。
class BaotaComposeTemplate {
  const BaotaComposeTemplate({
    required this.id,
    required this.name,
    this.remark = '',
    this.path = '',
  });

  final String id;
  final String name;
  final String remark;
  final String path;

  factory BaotaComposeTemplate.fromJson(Map<String, dynamic> json) {
    return BaotaComposeTemplate(
      id: baotaString(json['id']),
      name: baotaString(json['name']),
      remark: baotaString(json['remark'] ?? json['ps']),
      path: baotaString(json['path']),
    );
  }

  static List<BaotaComposeTemplate> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value))
      BaotaComposeTemplate.fromJson(item),
  ];
}

/// 异步部署任务（`create_async` 的返回值）。
class BaotaComposeTask {
  const BaotaComposeTask({required this.taskId, this.status = 'deploying'});

  final String taskId;
  final String status;

  factory BaotaComposeTask.fromJson(Map<String, dynamic> json) {
    return BaotaComposeTask(
      taskId: baotaString(json['task_id']),
      status: baotaString(json['status'], 'deploying'),
    );
  }
}

/// 部署任务当前状态与日志。
class BaotaComposeTaskLog {
  const BaotaComposeTaskLog({
    this.status = '',
    this.logs = '',
    this.resultMessage = '',
    this.errorMessage = '',
  });

  final String status;
  final String logs;
  final String resultMessage;
  final String errorMessage;

  bool get isSuccess => status == 'success' || status == 'successful';
  bool get isFailed => status == 'failed' || status == 'error';
  bool get isFinished => isSuccess || isFailed;

  factory BaotaComposeTaskLog.fromJson(Map<String, dynamic> json) {
    return BaotaComposeTaskLog(
      status: baotaString(json['status']),
      logs: baotaString(json['logs']),
      resultMessage: baotaString(json['result_msg']),
      errorMessage: baotaString(json['error_msg']),
    );
  }
}
