import '../../domain/entities/dashboard.dart';

/// 宝塔 `/system` 响应 → 应用统一的 [Dashboard] 模型。
///
/// 所有字段都做宽松解析：面板版本差异导致缺失时给空值/0，但计数与磁盘
/// 百分比优先使用接口返回值，不用假数据填充。
class BaotaDashboardMapper {
  const BaotaDashboardMapper._();

  static Dashboard parse(
    Map<String, dynamic> info, {
    required String host,
    String hostname = '',
    int? cronjobCount,
    int? appCount,
  }) {
    return Dashboard(
      base: parseBase(
        info,
        host: host,
        hostname: hostname,
        cronjobCount: cronjobCount,
        appCount: appCount,
      ),
      current: parseCurrent(info),
    );
  }

  static DashboardBase parseBase(
    Map<String, dynamic> info, {
    required String host,
    String hostname = '',
    int? cronjobCount,
    int? appCount,
  }) {
    final cpu = _list(info['cpu']);
    final system = _str(info['system']);
    final simpleSystem = _str(info['simple_system']);
    final cores = _int(cpu.length > 1 ? cpu[1] : null);

    return DashboardBase(
      // 宝塔没有公开的 hostname 接口；优先使用响应中的字段，
      // 没有时退回用户配置的服务器名称/地址。
      hostname: _firstNotEmpty(
        _str(info['hostname']),
        hostname,
        _str(info['title']),
        simpleSystem,
        system,
      ),
      ipV4Addr: host,
      os: system,
      platform: 'linux',
      platformFamily: _platformFamily(system),
      platformVersion: _platformVersion(system),
      prettyDistro: _firstNotEmpty(simpleSystem, _prettyDistro(system), ''),
      kernelArch: _arch(system),
      kernelVersion: '',
      cpuCores: _int(cpu.length > 4 ? cpu[4] : null) > 0 ? _int(cpu[4]) : cores,
      cpuLogicalCores: cores,
      cpuMhz: 0,
      cpuModelName: _str(cpu.length > 3 ? cpu[3] : null),
      virtualizationSystem: '',
      systemProxy: '',
      websiteNumber: _int(info['site_total']),
      databaseNumber: _int(info['database_total']),
      cronjobNumber: cronjobCount ?? 0,
      appInstalledNumber: appCount ?? 0,
      agentNumber: 0,
      containerNumber: _int(info['docker_run']),
    );
  }

  static DashboardCurrent parseCurrent(Map<String, dynamic> info) {
    final cpu = _list(info['cpu']);
    final mem = _map(info['mem']);
    final loadRaw = info['load'] ?? info['load_average'];
    final load = _map(loadRaw);
    final net = _map(info['network']);
    final cpuTimes = _map(info['cpu_times']);
    final io = _map(_map(info['iostat'])['ALL']);
    final disks = _list(info['disk'])
        .whereType<Map>()
        .map((row) => _parseDisk(Map<String, dynamic>.from(row)))
        .toList(growable: false);

    final cores = _int(cpu.length > 1 ? cpu[1] : null);
    final cpuPercent = _doubleList(cpu.length > 2 ? cpu[2] : null);
    final cpuUsedPercent = _double(cpu.isNotEmpty ? cpu[0] : null);
    final memoryTotal = _mbToBytes(mem['memTotal']);
    final memoryFree = _mbToBytes(mem['memFree']);
    final realUsed = _mbToBytes(mem['memRealUsed']);
    final memoryUsed = realUsed > 0
        ? realUsed
        : (memoryFree > 0 ? (memoryTotal - memoryFree).clamp(0, 1 << 62) : 0);
    final memoryUsedPercent = memoryTotal <= 0
        ? 0.0
        : (memoryUsed / memoryTotal * 100).clamp(0.0, 100.0).toDouble();
    final swapTotal = _mbToBytes(
      mem['swapTotal'] ?? mem['memSwapTotal'] ?? mem['swap_total'],
    );
    final swapUsed = _mbToBytes(
      mem['swapUsed'] ?? mem['memSwapUsed'] ?? mem['swap_used'],
    );
    double load1 = 0;
    double load5 = 0;
    double load15 = 0;
    if (load.isNotEmpty) {
      load1 = _double(load['one']);
      load5 = _double(load['five']);
      load15 = _double(load['fifteen']);
    } else if (loadRaw is List && loadRaw.length >= 3) {
      load1 = _double(loadRaw[0]);
      load5 = _double(loadRaw[1]);
      load15 = _double(loadRaw[2]);
    } else if (loadRaw is String) {
      final parts = loadRaw.split(RegExp(r'[\s,]+'));
      if (parts.length >= 3) {
        load1 = _double(parts[0]);
        load5 = _double(parts[1]);
        load15 = _double(parts[2]);
      }
    }

    return DashboardCurrent(
      uptimeSeconds: _parseUptime(_str(info['time'])),
      timeSinceUptime: _str(info['time']),
      shotTime: _str(info['systemdate']),
      procs:
          _int(cpuTimes['总进程数']) +
          _int(cpuTimes['total']) +
          _int(cpuTimes['procs']),
      load1: load1,
      load5: load5,
      load15: load15,
      loadUsagePercent: cores <= 0
          ? 0
          : (load1 / cores * 100).clamp(0.0, 100.0).toDouble(),
      cpuTotal: cores,
      cpuUsed: cores <= 0 ? 0 : cpuUsedPercent / 100 * cores,
      cpuUsedPercent: cpuUsedPercent,
      cpuPercent: cpuPercent,
      cpuDetailedPercent: cpuPercent,
      memoryTotal: memoryTotal,
      memoryUsed: memoryUsed,
      memoryFree: _mbToBytes(mem['memFree']),
      memoryAvailable: _mbToBytes(mem['memAvailable']),
      memoryCache: _mbToBytes(mem['memCached']) + _mbToBytes(mem['memBuffers']),
      memoryUsedPercent: memoryUsedPercent,
      swapMemoryTotal: swapTotal,
      swapMemoryUsed: swapUsed,
      swapMemoryAvailable: (swapTotal - swapUsed).clamp(0, swapTotal).toInt(),
      swapMemoryUsedPercent: swapTotal <= 0
          ? 0
          : (swapUsed / swapTotal * 100).clamp(0.0, 100.0).toDouble(),
      netBytesSent: _int(info['upTotal'] ?? net['upTotal']),
      netBytesRecv: _int(info['downTotal'] ?? net['downTotal']),
      ioCount: _int(io['read_count']) + _int(io['write_count']),
      ioReadBytes: _int(io['read_bytes']),
      ioReadTime: _int(io['read_time']),
      ioWriteBytes: _int(io['write_bytes']),
      ioWriteTime: _int(io['write_time']),
      disks: disks,
      topCpuItems: const [],
      topMemItems: const [],
      gpus: const [],
      xpus: const [],
    );
  }

  static DiskUsage _parseDisk(Map<String, dynamic> json) {
    final bytes = _list(json['byte_size']);
    final total = bytes.isNotEmpty ? _int(bytes[0]) : 0;
    final used = bytes.length > 1 ? _int(bytes[1]) : 0;
    final free = bytes.length > 2 ? _int(bytes[2]) : (total - used);
    final size = _list(json['size']);
    final usedPercent = size.length > 3
        ? _percent(size[3]) ?? _ratio(used, total)
        : _ratio(used, total);
    final inodes = _list(json['inodes']);
    final inodesTotal = inodes.isNotEmpty ? _int(inodes[0]) : 0;
    final inodesUsed = inodes.length > 1 ? _int(inodes[1]) : 0;
    final inodesFree = inodes.length > 2 ? _int(inodes[2]) : 0;

    return DiskUsage(
      path: _str(json['path']),
      device: _str(json['filesystem']),
      fsType: _str(json['type']),
      total: total,
      used: used,
      free: free,
      usedPercent: usedPercent,
      inodesTotal: inodesTotal,
      inodesUsed: inodesUsed,
      inodesFree: inodesFree,
      inodesUsedPercent: inodes.length > 3
          ? _percent(inodes[3]) ?? _ratio(inodesUsed, inodesTotal)
          : _ratio(inodesUsed, inodesTotal),
    );
  }

  static int _parseUptime(String value) {
    if (value.isEmpty) return 0;
    var seconds = 0;
    final matches = RegExp(
      r'(\d+(?:\.\d+)?)\s*(天|日|小时|时|分钟|分|秒|days?|hours?|minutes?|mins?|seconds?|secs?|d|h|m|s)',
      caseSensitive: false,
    ).allMatches(value);
    for (final match in matches) {
      final amount = double.tryParse(match.group(1) ?? '') ?? 0;
      final unit = (match.group(2) ?? '').toLowerCase();
      if (unit.startsWith('天') ||
          unit.startsWith('日') ||
          unit == 'd' ||
          unit.startsWith('day')) {
        seconds += (amount * Duration.secondsPerDay).round();
      } else if (unit.startsWith('小时') ||
          unit.startsWith('时') ||
          unit == 'h' ||
          unit.startsWith('hour')) {
        seconds += (amount * Duration.secondsPerHour).round();
      } else if (unit.startsWith('分') ||
          unit == 'm' ||
          unit.startsWith('min')) {
        seconds += (amount * Duration.secondsPerMinute).round();
      } else {
        seconds += amount.round();
      }
    }
    return seconds;
  }

  static String _platformFamily(String system) {
    final lower = system.toLowerCase();
    if (lower.contains('ubuntu')) return 'ubuntu';
    if (lower.contains('debian')) return 'debian';
    if (lower.contains('centos')) return 'centos';
    if (lower.contains('fedora')) return 'fedora';
    if (lower.contains('alpine')) return 'alpine';
    if (lower.contains('rocky')) return 'rocky';
    if (lower.contains('almalinux')) return 'almalinux';
    if (lower.contains('opensuse') || lower.contains('suse')) return 'suse';
    if (lower.contains('arch')) return 'arch';
    if (lower.contains('linux')) return 'linux';
    return '';
  }

  static String _platformVersion(String system) {
    final match = RegExp(
      r'(?:Linux|Debian|Ubuntu|CentOS|Fedora|Alpine)\s+([\d.]+)',
    ).firstMatch(system);
    return match?.group(1) ?? '';
  }

  static String _prettyDistro(String system) {
    if (system.isEmpty) return '';
    final withoutArch = system
        .replaceAll(RegExp(r'\s*x86_64.*$'), '')
        .replaceAll(RegExp(r'\s*aarch64.*$'), '')
        .replaceAll(RegExp(r'\s*\(.*\)$'), '')
        .trim();
    return withoutArch;
  }

  static String _arch(String system) {
    if (system.contains('x86_64') || system.contains('amd64')) return 'x86_64';
    if (system.contains('aarch64') || system.contains('arm64')) return 'arm64';
    if (system.contains('i686') || system.contains('i386')) return 'x86';
    return '';
  }

  static int _mbToBytes(Object? value) {
    final mb = _double(value);
    if (mb <= 0) return 0;
    return (mb * 1024 * 1024).round();
  }

  static double _ratio(int used, int total) {
    if (total <= 0) return 0;
    return (used / total * 100).clamp(0.0, 100.0).toDouble();
  }

  static double? _percent(Object? value) {
    if (value is num) return value.toDouble();
    final text = value?.toString() ?? '';
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(text);
    return match == null ? null : double.tryParse(match.group(1)!);
  }

  static String _firstNotEmpty(
    String first, [
    String second = '',
    String third = '',
    String fourth = '',
    String fifth = '',
  ]) {
    if (first.isNotEmpty) return first;
    if (second.isNotEmpty) return second;
    if (third.isNotEmpty) return third;
    if (fourth.isNotEmpty) return fourth;
    return fifth;
  }

  static Map<String, dynamic> _map(Object? value) {
    return value is Map ? Map<String, dynamic>.from(value) : const {};
  }

  static List<dynamic> _list(Object? value) {
    return value is List ? value : const [];
  }

  static List<double> _doubleList(Object? value) {
    return value is List
        ? value.map(_double).toList(growable: false)
        : const <double>[];
  }

  static String _str(Object? value) => value?.toString().trim() ?? '';

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  static double _double(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0.0;
  }
}
