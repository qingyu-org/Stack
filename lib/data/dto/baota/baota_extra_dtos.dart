/// 宝塔站点扩展能力、备份与 ACME 证书的轻量 DTO。
///
/// 面板不同版本返回的字段差异较大，这里只保留界面真正使用的字段，并在
/// 解析时保持宽容：未知字段忽略，缺失字段按空值处理。
library;

import 'dart:convert';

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
    // 宝塔 backup 表使用 filename 保存完整路径，name 只是文件名；
    // 部分接口/Mock 会直接提供 path，这里两者兼容。
    final path = '${json['filename'] ?? json['path'] ?? ''}'.trim();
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

  DateTime? get expiresAt =>
      expires <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(expires * 1000);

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
      expires:
          int.tryParse('${json['expires'] ?? json['cert_timeout'] ?? 0}') ?? 0,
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
  const BaotaDnsCatalog({this.configs = const [], this.providers = const []});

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
    this.log = '',
    this.addTime = '',
    this.progressText = '',
    this.start,
    this.end,
  });

  final String id;
  final String name;
  final String status;

  /// 进度百分比（0-100）；面板未返回时为 `null`。
  final int? progress;
  final String message;

  /// 面板附带的任务日志尾部（`/task?action=get_task_lists` 的 `log`）。
  final String log;
  final String addTime;

  /// 任务输出里最近一次出现的进度（如 `23%`）。
  ///
  /// 宝塔按行把任务输出（`btpip`/`wget` 之类的下载与编译输出）塞进 `%` 字段，
  /// 而不是写 `progress`，所以只能从输出里取最后一个百分比作为进度。
  final String progressText;

  /// 任务开始 / 结束时间（Unix 秒）；面板未返回时为 `null`。
  final int? start;
  final int? end;

  /// 宝塔任务状态：`0` 排队，`-1` 执行中，`1` 执行结束。
  ///
  /// 旧版本/测试里也可能返回 `running`、`error` 之类的文本，这里统一
  /// 兼容。注意 `1` 只代表脚本执行结束，不代表安装检查通过，最终结果
  /// 还要通过 `get_soft_find` 的 `setup` 或服务状态确认。
  String get _statusText => status.trim().toLowerCase();

  bool get isWaiting {
    final text = _statusText;
    return text == '0' ||
        text.contains('wait') ||
        text.contains('pending') ||
        text.contains('queue') ||
        text.contains('等待') ||
        text.contains('排队');
  }

  bool get isRunning {
    final text = _statusText;
    return text == '-1' ||
        text.contains('run') ||
        text.contains('process') ||
        text.contains('doing') ||
        text.contains('正在') ||
        text.contains('执行中');
  }

  /// 任务明确失败：旧的文本状态或部分面板会用 `error` / `failed`。
  /// 宝塔原生任务表没有独立的失败状态，脚本结束（`1`）后需要再确认安装结果。
  bool get isFailed {
    final text = _statusText;
    return text.contains('fail') ||
        text.contains('error') ||
        text == 'false' ||
        text.contains('失败');
  }

  /// 任务是否仍在排队或执行。
  bool get isActive => isWaiting || isRunning;

  /// 任务脚本是否已结束（成功或失败）。
  bool get isFinished {
    if (isFailed) return true;
    final text = _statusText;
    return text == '1' ||
        text.contains('done') ||
        text.contains('finish') ||
        text.contains('complete') ||
        text.contains('success') ||
        text.contains('完成') ||
        text.contains('结束');
  }

  /// 任务创建时间；面板返回 `2026-12-22 21:27:05` 或 Unix 秒级时间戳。
  DateTime? get createdAtOrNull {
    final text = addTime.trim();
    if (text.isEmpty) return null;
    final epoch = int.tryParse(text);
    if (epoch != null) {
      if (epoch > 1000000000000) {
        return DateTime.fromMillisecondsSinceEpoch(epoch);
      }
      if (epoch > 1000000000) {
        return DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
      }
    }
    final normalized = text.replaceFirst('T', ' ');
    return DateTime.tryParse(normalized);
  }

  /// 用于和“刚提交的安装任务”匹配的文本：名称 + 消息。
  String get searchableText => '$name $message'.toLowerCase();

  /// 任务脚本是否在下载安装包（面板任务输出的“Downloading”阶段）。
  bool get isDownloading {
    final text = log.toLowerCase();
    return text.contains('downloading') || text.contains('下载中');
  }

  /// 把面板给出的秒级时间戳转成 `2026-12-23 00:31:08` 这样的时间文本。
  static String formatEpoch(int? seconds) {
    if (seconds == null || seconds <= 0) return '';
    final time = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  /// 任务是否属于软件安装（名称或消息里带“安装 / install”）。
  bool get isInstallLike {
    final text = searchableText;
    return text.contains('安装') || text.contains('install');
  }

  /// 任务输出里能证明安装失败的行（MySQL 安装脚本的失败提示）。
  String? get failureLine {
    for (final raw in log.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final lower = line.toLowerCase();
      if (lower.contains('[error]') ||
          lower.contains('[错误]') ||
          lower.contains('error:') ||
          line.contains('安装失败') ||
          line.contains('执行失败') ||
          line.contains('配置失败') ||
          line.contains('下载失败')) {
        return line;
      }
    }
    return null;
  }

  /// 任务输出里出现了明确的失败提示；宝塔原生任务状态只有“排队/执行中/
  /// 结束”，脚本失败时状态同样会变成 `1`，不能只看状态判断结果。
  bool get hasFailureLog => failureLine != null;

  /// 更新进度、日志等展示字段，其余字段保持不变。
  BaotaBackgroundTask copyWith({
    String? id,
    String? status,
    String? message,
    String? log,
  }) => BaotaBackgroundTask(
    id: id ?? this.id,
    name: name,
    status: status ?? this.status,
    progress: progress,
    message: message ?? this.message,
    log: log ?? this.log,
    addTime: addTime,
    progressText: progressText,
    start: start,
    end: end,
  );

  factory BaotaBackgroundTask.fromJson(Map<String, dynamic> json) {
    final rawProgress = json['progress'] ?? json['speed'] ?? json['percent'];
    int? progress;
    if (rawProgress is num) {
      progress = rawProgress.round();
    } else if (rawProgress is String) {
      progress = int.tryParse(rawProgress.replaceAll('%', '').trim());
    }
    final log = _textOfLog(json['log'] ?? json['logs']);
    final progressText = progress == null ? _percentOf(log) : '';
    if (progress == null && progressText.isNotEmpty) {
      progress = int.tryParse(progressText.replaceAll('%', '').trim());
    }
    return BaotaBackgroundTask(
      id: '${json['id'] ?? json['task_id'] ?? ''}',
      name:
          '${json['name'] ?? json['task_name'] ?? json['title'] ?? json['action'] ?? ''}'
              .trim(),
      status: '${json['status'] ?? json['state'] ?? ''}'.trim(),
      progress: progress,
      message: '${json['msg'] ?? json['message'] ?? json['ps'] ?? ''}'.trim(),
      log: log,
      addTime: '${json['addtime'] ?? json['add_time'] ?? json['time'] ?? ''}'
          .trim(),
      progressText: progressText,
      start: _intOf(json['start']),
      end: _intOf(json['end']),
    );
  }

  static int? _intOf(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  /// 任务输出里最后一个百分比（面板的下载/安装输出以 `...23% 972K 57s` 结尾）。
  static String _percentOf(String log) {
    if (log.isEmpty) return '';
    final matches = RegExp(r'(\d{1,3}(?:\.\d+)?)\s*%').allMatches(log);
    if (matches.isEmpty) return '';
    return '${matches.last.group(1)}%';
  }

  static String _textOfLog(Object? value) {
    if (value is String) return value.trim();
    if (value is List) {
      return value
          .map((item) {
            if (item is Map) {
              final map = Map<String, dynamic>.from(item);
              for (final key in const ['line', 'text', 'msg', 'message']) {
                final nested = map[key];
                if (nested != null) return '$nested';
              }
              return '';
            }
            return '$item';
          })
          .where((line) => line.trim().isNotEmpty)
          .join('\n')
          .trim();
    }
    if (value is Map) {
      final map = Map<String, dynamic>.from(value);
      for (final key in const ['log', 'msg', 'message', 'data', 'content']) {
        final nested = map[key];
        if (nested is String && nested.trim().isNotEmpty) {
          return nested.trim();
        }
      }
    }
    return '';
  }

  static List<BaotaBackgroundTask> listFromJson(Object? value) {
    final raw = _extractTaskList(value, 0);
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          BaotaBackgroundTask.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// 面板不同版本会把任务数组包在 `data` / `list` / `msg` 等字段里，
  /// 逐层拆到数组为止，避免结构不同就误显示为空队列。
  static Object? _extractTaskList(Object? value, int depth) {
    if (value is List) return value;
    if (depth >= 5) return null;
    // 部分面板版本会把任务列表序列化成 JSON 字符串放进 msg/data。
    if (value is String) {
      final text = value.trim();
      if (!text.startsWith('[') && !text.startsWith('{')) return null;
      try {
        return _extractTaskList(jsonDecode(text), depth + 1);
      } catch (_) {
        return null;
      }
    }
    if (value is! Map) return null;
    for (final key in const [
      'data',
      'list',
      'items',
      'tasks',
      'task',
      'task_list',
      'rows',
      'records',
      'msg',
    ]) {
      final nested = value[key];
      if (nested == null) continue;
      final found = _extractTaskList(nested, depth + 1);
      if (found != null) return found;
    }
    return null;
  }
}

/// 任务的时间信息：宝塔任务表给的是 Unix 秒，界面要显示创建时间与耗时。
///
/// 编译安装（MySQL/PHP）通常要几十分钟，结束时间 `end` 在任务运行期间为
/// 空，耗时按“当前时间 - 开始时间”实时计算。
extension BaotaBackgroundTaskTiming on BaotaBackgroundTask {
  /// 已执行时长；任务没开始时为 `null`。
  Duration? get elapsedOrNull {
    final started = start;
    if (started == null || started <= 0) return null;
    final finished = end;
    final endSeconds = finished != null && finished > 0
        ? finished
        : DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final seconds = endSeconds - started;
    return seconds < 0 ? null : Duration(seconds: seconds);
  }

  /// 运行时长文本：`12 秒`、`5 分 62 秒`、`1 小时 5 分`；没开始时为空。
  String get elapsedTextOrEmpty {
    final elapsed = elapsedOrNull;
    if (elapsed == null) return '';
    if (elapsed.inSeconds < 60) return '${elapsed.inSeconds} 秒';
    if (elapsed.inMinutes < 60) {
      final seconds = elapsed.inSeconds % 60;
      return seconds == 0
          ? '${elapsed.inMinutes} 分钟'
          : '${elapsed.inMinutes} 分 $seconds 秒';
    }
    return '${elapsed.inHours} 小时 ${elapsed.inMinutes % 60} 分';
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

  String get homePath => path.replaceFirst(RegExp(r'/bin/java$'), '').trim();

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
        if (item is Map) BaotaJdk.fromJson(Map<String, dynamic>.from(item)),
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
        if (item is Map)
          BaotaJavaProject.fromJson(Map<String, dynamic>.from(item)),
    ];
  }
}
