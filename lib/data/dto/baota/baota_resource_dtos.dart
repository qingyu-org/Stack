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
    this.domainCount = 0,
    this.sslEndTime = '',
  });

  final String id;
  final String name;
  final String path;

  /// 面板原样返回的状态，常见为 `1` / `0` 或 `running` / `stopped`。
  final String status;
  final String remark;
  final String type;

  /// 站点绑定的域名数量（面板只给数量，域名列表需要单独接口）。
  final int domainCount;

  /// SSL 到期时间戳/日期；未配置时为空。
  final String sslEndTime;

  /// 三态运行状态：`true` 运行、`false` 停止、`null` 未知。
  ///
  /// 宝塔不同版本可能不返回 `status`，或返回本客户端未识别的值。此时必须
  /// 保留“未知”，不能当成停止，否则界面会误提供启动操作并改变服务状态。
  bool? get isRunning => _parseSiteRunning(status);

  factory BaotaSite.fromJson(Map<String, dynamic> json) {
    final ssl = json['ssl'];
    return BaotaSite(
      id: baotaFirstString(json, ['id', 'site_id', 'siteId']),
      name: baotaFirstString(json, ['name', 'site_name', 'siteName']),
      path: baotaFirstString(json, ['path', 'sitePath']),
      status: baotaFirstString(json, ['status', 'state']),
      remark: baotaFirstString(json, ['ps', 'remark', 'description']),
      type: baotaFirstString(json, ['type', 'project_type', 'projectType']),
      domainCount: baotaFirstInt(json, ['domain', 'domain_count']) ?? 0,
      sslEndTime: ssl is Map
          ? baotaFirstString(Map<String, dynamic>.from(ssl), [
              'endtime',
              'end_time',
              'not_after',
            ])
          : baotaFirstString(json, ['ssl_endtime', 'sslEndTime']),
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

  static List<BaotaDatabase> listFromJson(Object? value) {
    final rows = baotaRawList(value);
    return [
      for (final item in rows)
        if (item is Map)
          BaotaDatabase.fromJson(Map<String, dynamic>.from(item))
        // `/database?action=GetDatabaseList` 返回 [["库名"], ...]。
        else if (item is List && item.isNotEmpty)
          BaotaDatabase(
            id: '',
            name: item.first?.toString() ?? '',
            remark: item.length > 1 ? item[1]?.toString() ?? '' : '',
          ),
    ];
  }
}

/// MySQL 二进制日志状态（`BinLog&status=1`）。
class BaotaBinlogStatus {
  const BaotaBinlogStatus({
    this.enabled = false,
    this.sizeBytes = 0,
  });

  final bool enabled;
  final int sizeBytes;

  factory BaotaBinlogStatus.fromJson(Object? value) {
    if (value is! Map) return const BaotaBinlogStatus();
    final rawEnabled = value['binlog_status'];
    final rawSize = value['size'];
    return BaotaBinlogStatus(
      enabled:
          rawEnabled == true ||
          rawEnabled == 1 ||
          '$rawEnabled'.toLowerCase() == 'true',
      sizeBytes: baotaInt(rawSize) ?? 0,
    );
  }
}

/// 单个二进制日志文件。
class BaotaBinlogFile {
  const BaotaBinlogFile({
    required this.name,
    this.path = '',
    this.sizeBytes = 0,
    this.current = false,
  });

  final String name;
  final String path;
  final int sizeBytes;
  final bool current;

  factory BaotaBinlogFile.fromJson(Map<String, dynamic> json) {
    final rawCurrent = json['current'];
    return BaotaBinlogFile(
      name: baotaString(json['name']),
      path: baotaString(json['path']),
      sizeBytes: baotaInt(json['size']) ?? 0,
      current:
          rawCurrent == true ||
          rawCurrent == 1 ||
          '$rawCurrent'.toLowerCase() == 'true',
    );
  }

  static List<BaotaBinlogFile> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaBinlogFile.fromJson(item),
  ];
}

/// 面板数据库详情（`GetInfo`）。
class BaotaDatabaseInfo {
  const BaotaDatabaseInfo({
    required this.name,
    this.dataSize = '',
    this.tables = const [],
  });

  final String name;
  final String dataSize;
  final List<String> tables;

  factory BaotaDatabaseInfo.fromJson(Map<String, dynamic> json) {
    final rawTables = json['tables'];
    final tables = <String>[];
    if (rawTables is List) {
      for (final item in rawTables) {
        final value = item is List && item.isNotEmpty
            ? '${item.first}'
            : '$item';
        if (value.trim().isNotEmpty) tables.add(value.trim());
      }
    }
    return BaotaDatabaseInfo(
      name: baotaString(json['database'] ?? json['name']),
      dataSize: baotaString(json['data_size'] ?? json['size']),
      tables: tables,
    );
  }
}

class BaotaCronJob {
  const BaotaCronJob({
    required this.id,
    required this.name,
    this.type = '',
    this.status = '',
    this.period = '',
    this.remark = '',
    this.where1 = '',
    this.whereHour = '',
    this.whereMinute = '',
    this.week = '',
    this.shellType = '',
    this.command = '',
    this.note = '',
    this.target = '',
    this.save = 3,
    this.backupTo = 'localhost',
    this.dbType = '',
    this.exclusion = '',
  });

  final String id;
  final String name;
  final String type;
  final String status;
  final String period;
  final String remark;

  /// 周期值：`minute-n` / `hour-n` / `day-n` 为间隔数，`week` 为星期，
  /// `month` 为日期。
  final String where1;

  /// 面板 `where_hour`，每天/每周/每月/每 N 天任务的小时。
  final String whereHour;

  /// 面板 `where_minute`，每小时/每天/每周/每月/每 N 天任务的分钟。
  final String whereMinute;

  /// 每周任务的星期值；部分版本存在 `where1`，这里统一保留。
  final String week;

  /// 任务类型，常见为 `toShell` / `toUrl`。
  final String shellType;
  final String command;
  final String note;

  /// 网站/数据库备份任务的目标名称（面板 `sName`）。
  final String target;

  /// 备份保留份数（面板 `save`）。
  final int save;

  /// 备份存储位置（面板 `backupTo`，本地为 `localhost`）。
  final String backupTo;

  /// 数据库备份类型（面板 `db_type`）。
  final String dbType;

  /// 网站备份的排除规则（面板 `sBody`），编辑时需要原样保留。
  final String exclusion;

  /// 三态启用状态：未知时返回 `null`，界面不得据此切换任务。
  bool? get isEnabled => _parseCronEnabled(status);

  factory BaotaCronJob.fromJson(Map<String, dynamic> json) {
    final minute = baotaFirstString(json, ['minute', 'where_minute']);
    final hour = baotaFirstString(json, ['hour', 'where_hour']);
    final where1 = baotaString(json['where1']);
    final period = hour.isNotEmpty && minute.isNotEmpty
        ? '$hour:$minute'
        : (hour.isNotEmpty ? hour : minute);
    final rawType = baotaFirstString(json, ['type', 'cron_type']);
    final rawShellType = baotaFirstString(json, ['sType']);
    // 旧版面板曾用 `toBackup` 表示备份网站，统一成表单使用的 `site`。
    final shellType = rawShellType == 'toBackup' ? 'site' : rawShellType;
    final rawTarget = baotaFirstString(json, ['sName']);
    final isBackup = shellType == 'site' || shellType == 'database';
    final rawNote = baotaFirstString(json, ['rname']);
    final sBody = baotaString(json['sBody']);
    // 旧版客户端曾把备份目标误写进 `sBody`，避免把它当成排除规则回传。
    final rawExclusion = sBody.trim() == rawTarget.trim() ? '' : sBody;
    final urlAddress = baotaString(json['urladdress'] ?? json['urlAddress']);
    final rawWeek = rawType == 'week'
        ? (where1.isNotEmpty ? where1 : baotaString(json['week']))
        : baotaString(json['week']);
    final save = int.tryParse(baotaString(json['save'])) ?? 3;
    final backupTo = baotaString(json['backupTo'] ?? json['backup_to']);
    return BaotaCronJob(
      id: baotaFirstString(json, ['id', 'cron_id']),
      name: baotaFirstString(json, ['name', 'cron_name']),
      type: rawType,
      status: baotaFirstString(json, ['status', 'state']),
      period: period.isNotEmpty ? period : where1,
      remark: baotaFirstString(json, ['ps', 'remark', 'description']),
      where1: where1,
      whereHour: hour,
      whereMinute: minute,
      week: rawWeek,
      shellType: shellType,
      command: isBackup
          ? ''
          : (shellType == 'toUrl' && urlAddress.isNotEmpty
                ? urlAddress
                : sBody),
      note: rawNote.isNotEmpty ? rawNote : (isBackup ? '' : rawTarget),
      target: isBackup ? rawTarget : '',
      save: save < 1 ? 3 : save,
      backupTo: backupTo.isNotEmpty ? backupTo : 'localhost',
      dbType: baotaString(json['db_type'] ?? json['dbType']),
      exclusion: isBackup ? rawExclusion : '',
    );
  }

  static List<BaotaCronJob> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaCronJob.fromJson(item),
  ];
}

/// FTP 账户（`/data?table=ftps`）。
class BaotaFtpUser {
  const BaotaFtpUser({
    required this.id,
    required this.name,
    this.path = '',
    this.remark = '',
    this.active = true,
  });

  final String id;
  final String name;
  final String path;
  final String remark;
  final bool active;

  factory BaotaFtpUser.fromJson(Map<String, dynamic> json) {
    final status = baotaString(json['status']).toLowerCase();
    return BaotaFtpUser(
      id: baotaString(json['id']),
      name: baotaFirstString(json, ['name', 'ftp_username', 'username']),
      path: baotaString(json['path']),
      remark: baotaString(json['ps'] ?? json['remark']),
      active: status.isEmpty || status == '1' || status == 'true',
    );
  }

  static List<BaotaFtpUser> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaFtpUser.fromJson(item),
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

  /// 三态运行状态：`true` 运行、`false` 已停止、`null` 未知/过渡态。
  ///
  /// `paused`、`restarting` 等过渡状态不是“停止”，也不是“运行”，统一返回
  /// `null`，避免界面在不可靠状态下发送 start/stop。
  bool? get isRunning => _parseContainerRunning(state, status);

  bool get isPaused => state.toLowerCase() == 'paused';

  factory BaotaDockerContainer.fromJson(Map<String, dynamic> json) {
    final rawPorts = json['ports'] ?? json['port'];
    return BaotaDockerContainer(
      id: baotaFirstString(json, ['id', 'container_id', 'containerId']),
      name: baotaFirstString(json, [
        'name',
        'container_name',
        'containerName',
      ]).replaceFirst('/', ''),
      image: baotaFirstString(json, ['image', 'image_name']),
      state: baotaFirstString(json, ['state', 'status']),
      status: baotaFirstString(json, ['status', 'state']),
      ports: _dockerPortLabels(rawPorts),
    );
  }

  /// 把 `{"80/tcp": [{"HostIp": "0.0.0.0", "HostPort": "8080"}]}`
  /// 或旧版的字符串/数组统一成 `8080 → 80/tcp` 形式的短标签。
  static List<String> _dockerPortLabels(Object? raw) {
    if (raw is Map) {
      final labels = <String>[];
      for (final entry in raw.entries) {
        final container = entry.key.toString();
        final binding = entry.value;
        if (binding is List && binding.isNotEmpty) {
          for (final item in binding) {
            if (item is Map) {
              final host = baotaString(item['HostPort']);
              if (host.isNotEmpty) labels.add('$host → $container');
            }
          }
        } else if (binding is String && binding.isNotEmpty) {
          labels.add('$binding → $container');
        }
      }
      return labels;
    }
    if (raw is List) {
      return [for (final port in raw) baotaString(port)];
    }
    if (raw is String && raw.isNotEmpty) return [raw];
    return const [];
  }

  static List<BaotaDockerContainer> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value))
      BaotaDockerContainer.fromJson(item),
  ];
}

const _trueTokens = {
  '1',
  'true',
  'running',
  'start',
  'started',
  'on',
  'enabled',
};

const _falseTokens = {'0', 'false', 'stopped', 'stop', 'off', 'disabled'};

bool? _parseSiteRunning(String status) {
  final normalized = status.trim().toLowerCase();
  if (normalized.isEmpty) return null;
  if (_trueTokens.contains(normalized)) return true;
  if (_falseTokens.contains(normalized)) return false;
  return null;
}

bool? _parseCronEnabled(String status) {
  final normalized = status.trim().toLowerCase();
  if (normalized.isEmpty) return null;
  if (_trueTokens.contains(normalized)) return true;
  if (_falseTokens.contains(normalized)) return false;
  return null;
}

bool? _parseContainerRunning(String state, String status) {
  final normalizedState = state.trim().toLowerCase();
  final normalizedStatus = status.trim().toLowerCase();
  if (normalizedState.isEmpty && normalizedStatus.isEmpty) return null;

  if (normalizedState == 'running') return true;

  // 过渡态不是“停止”，不能据此提供 start 操作。
  if (normalizedState == 'paused' ||
      normalizedState == 'restarting' ||
      normalizedState == 'removing') {
    return null;
  }

  const stoppedStates = {'exited', 'dead', 'created', 'stopped', 'stop', 'off'};
  if (stoppedStates.contains(normalizedState)) return false;

  if (normalizedStatus.isEmpty) return null;
  // Docker 的 paused 容器状态文本是 “Up ... (Paused)”，必须先排除。
  if (normalizedStatus.contains('paused') ||
      normalizedStatus.contains('restarting') ||
      normalizedStatus.contains('removing')) {
    return null;
  }
  if (normalizedStatus.startsWith('up') ||
      normalizedStatus.contains('running')) {
    return true;
  }
  if (normalizedStatus.startsWith('exited') ||
      normalizedStatus.startsWith('created') ||
      normalizedStatus.startsWith('dead') ||
      normalizedStatus.startsWith('stopped')) {
    return false;
  }
  return null;
}

/// 宝塔 MySQL 用户及其可登录主机。
class BaotaMysqlUser {
  const BaotaMysqlUser({required this.name, this.hosts = const []});

  final String name;
  final List<BaotaMysqlHost> hosts;

  factory BaotaMysqlUser.fromJson(Map<String, dynamic> json) {
    final rawHosts = json['list'];
    return BaotaMysqlUser(
      name: baotaFirstString(json, ['user', 'username']),
      hosts: rawHosts is List
          ? [
              for (final item in rawHosts)
                if (item is Map)
                  BaotaMysqlHost.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }

  static List<BaotaMysqlUser> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaMysqlUser.fromJson(item),
  ];
}

class BaotaMysqlHost {
  const BaotaMysqlHost({required this.host, this.hasPassword = false});

  final String host;
  final bool hasPassword;

  factory BaotaMysqlHost.fromJson(Map<String, dynamic> json) {
    final password = baotaString(json['password']);
    return BaotaMysqlHost(
      host: baotaFirstString(json, ['host']),
      hasPassword: password == '有' || password == 'yes' || password == 'true',
    );
  }
}
