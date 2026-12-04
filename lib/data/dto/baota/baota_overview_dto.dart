import 'baota_parsing.dart';

/// 宝塔系统状态。
///
/// `/system?action=GetSystemTotal` 只有 CPU/内存/版本/运行时间，
/// `/system?action=GetNetWork` 才有负载、磁盘、网卡速率与资源计数。
/// 这里把两个响应合并：能读到就填充，读不到保持 `null`，界面显示“未知”。
class BaotaOverview {
  const BaotaOverview({
    this.system = '',
    this.hostname = '',
    this.version = '',
    this.cpuUsagePercent,
    this.cpuCores,
    this.memoryTotalMb,
    this.memoryUsedMb,
    this.memoryFreeMb,
    this.memoryAvailableMb,
    this.uptime = '',
    this.load1,
    this.load5,
    this.load15,
    this.loadMax,
    this.loadLimit,
    this.loadSafe,
    this.disks = const [],
    this.diskIo = const [],
    this.networkInterfaces = const [],
    this.cpuTimes,
    this.memoryBuffersMb,
    this.memoryCachedMb,
    this.dockerRunning,
    this.networkUpKb,
    this.networkDownKb,
    this.upTotalBytes,
    this.downTotalBytes,
    this.siteCount,
    this.databaseCount,
    this.ftpCount,
  });

  final String system;
  final String hostname;
  final String version;
  final double? cpuUsagePercent;
  final int? cpuCores;
  final int? memoryTotalMb;
  final int? memoryUsedMb;
  final int? memoryFreeMb;
  final int? memoryAvailableMb;
  final String uptime;
  final double? load1;
  final double? load5;
  final double? load15;
  final int? loadMax;
  final int? loadLimit;
  final double? loadSafe;
  final List<BaotaDisk> disks;

  /// 每个块设备的累计读写字节/次数（`GetNetWork.iostat`）。
  final List<BaotaDiskIo> diskIo;

  /// 每块网卡的实时速率和累计流量。
  final List<BaotaNetworkInterface> networkInterfaces;

  /// CPU 时间占比（user/system/iowait/idle）。
  final BaotaCpuTimes? cpuTimes;

  final int? memoryBuffersMb;
  final int? memoryCachedMb;

  /// 当前运行的 Docker 容器数量。
  final bool? dockerRunning;

  /// 实时上行/下行速率（KB/s）。
  final double? networkUpKb;
  final double? networkDownKb;

  /// 开机以来的累计流量（字节）。
  final int? upTotalBytes;
  final int? downTotalBytes;

  final int? siteCount;
  final int? databaseCount;
  final int? ftpCount;

  double? get memoryUsedPercent {
    final total = memoryTotalMb;
    final used = memoryUsedMb;
    if (total == null || used == null || total <= 0) return null;
    return (used / total * 100).clamp(0, 100).toDouble();
  }

  double? get primaryDiskUsedPercent =>
      disks.isEmpty ? null : disks.first.usedPercent;

  /// 面板没有主机名接口时，用用户配置的服务器名称/地址兜底。
  BaotaOverview withHostname(String fallback) {
    if (hostname.isNotEmpty || fallback.trim().isEmpty) return this;
    return BaotaOverview(
      system: system,
      hostname: fallback.trim(),
      version: version,
      cpuUsagePercent: cpuUsagePercent,
      cpuCores: cpuCores,
      memoryTotalMb: memoryTotalMb,
      memoryUsedMb: memoryUsedMb,
      memoryFreeMb: memoryFreeMb,
      memoryAvailableMb: memoryAvailableMb,
      uptime: uptime,
      load1: load1,
      load5: load5,
      load15: load15,
      loadMax: loadMax,
      loadLimit: loadLimit,
      loadSafe: loadSafe,
      disks: disks,
      diskIo: diskIo,
      networkInterfaces: networkInterfaces,
      cpuTimes: cpuTimes,
      memoryBuffersMb: memoryBuffersMb,
      memoryCachedMb: memoryCachedMb,
      dockerRunning: dockerRunning,
      networkUpKb: networkUpKb,
      networkDownKb: networkDownKb,
      upTotalBytes: upTotalBytes,
      downTotalBytes: downTotalBytes,
      siteCount: siteCount,
      databaseCount: databaseCount,
      ftpCount: ftpCount,
    );
  }

  factory BaotaOverview.fromResponses(
    Map<String, dynamic> systemJson, {
    Object? diskJson,
    Object? networkJson,
    String fallbackHostname = '',
  }) {
    final network = networkJson is Map
        ? Map<String, dynamic>.from(networkJson)
        : const <String, dynamic>{};
    final system = baotaString(systemJson['system'] ?? network['system']);
    final hostname = _firstText([
      baotaString(systemJson['hostname'] ?? systemJson['hostName']),
      baotaString(network['hostname'] ?? network['hostName']),
      // GetNetWork 的 title 是面板别名，宝塔安装时通常就是服务器主机名。
      baotaString(network['title']),
      fallbackHostname,
    ]);

    final networkCpu = network['cpu'];
    final cpuUsage =
        baotaFirstDouble(systemJson, [
          'cpuRealUsed',
          'cpuUsed',
          'cpuUsedPercent',
        ]) ??
        (networkCpu is List && networkCpu.isNotEmpty
            ? baotaDouble(networkCpu[0])
            : null);
    final cpuCores =
        baotaFirstInt(systemJson, ['cpuNum', 'cpuCores']) ??
        (networkCpu is List && networkCpu.length > 1
            ? baotaInt(networkCpu[1])
            : null) ??
        (networkCpu is List && networkCpu.length > 4
            ? baotaInt(networkCpu[4])
            : null);

    final networkMem = network['mem'] is Map
        ? Map<String, dynamic>.from(network['mem'] as Map)
        : const <String, dynamic>{};
    final memSource = networkMem.isNotEmpty ? networkMem : systemJson;
    final memTotal = baotaFirstInt(memSource, ['memTotal', 'memoryTotal']);
    final memFree = baotaFirstInt(memSource, ['memFree', 'memoryFree']);
    final memUsed =
        baotaFirstInt(memSource, ['memRealUsed', 'memUsed', 'memoryUsed']) ??
        ((memTotal != null && memFree != null) ? memTotal - memFree : null);
    final memAvailable = baotaFirstInt(memSource, [
      'memAvailable',
      'memoryAvailable',
    ]);

    final load =
        network['load'] ??
        network['load_average'] ??
        systemJson['load'] ??
        systemJson['loadAverage'];
    double? load1, load5, load15;
    int? loadMax, loadLimit;
    double? loadSafe;
    if (load is Map) {
      final map = Map<String, dynamic>.from(load);
      load1 = baotaFirstDouble(map, ['one', '1']);
      load5 = baotaFirstDouble(map, ['five', '5']);
      load15 = baotaFirstDouble(map, ['fifteen', '15']);
      loadMax = baotaInt(map['max']);
      loadLimit = baotaInt(map['limit']);
      loadSafe = baotaDouble(map['safe']);
    } else if (load is List && load.length >= 3) {
      load1 = baotaDouble(load[0]);
      load5 = baotaDouble(load[1]);
      load15 = baotaDouble(load[2]);
    } else if (load is String) {
      final parts = load.split(RegExp(r'[\s,]+'));
      if (parts.length >= 3) {
        load1 = baotaDouble(parts[0]);
        load5 = baotaDouble(parts[1]);
        load15 = baotaDouble(parts[2]);
      }
    }

    final diskSource = diskJson != null ? diskJson : network['disk'];
    final disks = BaotaDisk.listFromJson(diskSource);

    final memoryBuffers = baotaFirstInt(memSource, ['memBuffers', 'buffers']);
    final memoryCached = baotaFirstInt(memSource, ['memCached', 'cached']);

    return BaotaOverview(
      system: system,
      hostname: hostname,
      version: baotaString(systemJson['version'] ?? network['version']),
      cpuUsagePercent: cpuUsage,
      cpuCores: cpuCores,
      memoryTotalMb: memTotal,
      memoryUsedMb: memUsed,
      memoryFreeMb: memFree,
      memoryAvailableMb: memAvailable,
      uptime: baotaString(
        systemJson['time'] ?? systemJson['uptime'] ?? network['time'],
      ),
      load1: load1,
      load5: load5,
      load15: load15,
      loadMax: loadMax,
      loadLimit: loadLimit,
      loadSafe: loadSafe,
      disks: disks,
      diskIo: BaotaDiskIo.listFromJson(network['iostat']),
      networkInterfaces: BaotaNetworkInterface.listFromJson(network['network']),
      cpuTimes: BaotaCpuTimes.fromJson(network['cpu_times']),
      memoryBuffersMb: memoryBuffers,
      memoryCachedMb: memoryCached,
      dockerRunning: baotaBool(network['docker_run']),
      networkUpKb: baotaDouble(network['up']),
      networkDownKb: baotaDouble(network['down']),
      upTotalBytes: baotaInt(network['upTotal'] ?? systemJson['upTotal']),
      downTotalBytes: baotaInt(network['downTotal'] ?? systemJson['downTotal']),
      siteCount: baotaInt(network['site_total'] ?? systemJson['site_total']),
      databaseCount: baotaInt(
        network['database_total'] ?? systemJson['database_total'],
      ),
      ftpCount: baotaInt(network['ftp_total'] ?? systemJson['ftp_total']),
    );
  }

  static String _firstText(List<String> values) {
    for (final value in values) {
      if (value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }
}

/// CPU 时间占比，面板返回的是百分比（0-100）。
class BaotaCpuTimes {
  const BaotaCpuTimes({this.user, this.system, this.iowait, this.idle});

  final double? user;
  final double? system;
  final double? iowait;
  final double? idle;

  static BaotaCpuTimes? fromJson(Object? value) {
    if (value is! Map) return null;
    final map = Map<String, dynamic>.from(value);
    final times = BaotaCpuTimes(
      user: baotaDouble(map['user']),
      system: baotaDouble(map['system']),
      iowait: baotaDouble(map['iowait']),
      idle: baotaDouble(map['idle']),
    );
    return times.user == null &&
            times.system == null &&
            times.iowait == null &&
            times.idle == null
        ? null
        : times;
  }
}

/// 块设备的累计 IO 计数；界面用两次采样差值计算实时速率。
class BaotaDiskIo {
  const BaotaDiskIo({
    required this.name,
    this.readBytes = 0,
    this.writeBytes = 0,
    this.readCount = 0,
    this.writeCount = 0,
  });

  final String name;
  final int readBytes;
  final int writeBytes;
  final int readCount;
  final int writeCount;

  static List<BaotaDiskIo> listFromJson(Object? value) {
    if (value is! Map) return const [];
    final result = <BaotaDiskIo>[];
    for (final entry in value.entries) {
      final name = entry.key.toString();
      final raw = entry.value;
      if (name.toLowerCase() == 'all' || raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      result.add(
        BaotaDiskIo(
          name: name,
          readBytes: baotaInt(map['read_bytes']) ?? 0,
          writeBytes: baotaInt(map['write_bytes']) ?? 0,
          readCount: baotaInt(map['read_count']) ?? 0,
          writeCount: baotaInt(map['write_count']) ?? 0,
        ),
      );
    }
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }
}

/// 单块网卡的实时速率与累计流量。
class BaotaNetworkInterface {
  const BaotaNetworkInterface({
    required this.name,
    this.upKb,
    this.downKb,
    this.upTotalBytes,
    this.downTotalBytes,
    this.upPackets,
    this.downPackets,
  });

  final String name;
  final double? upKb;
  final double? downKb;
  final int? upTotalBytes;
  final int? downTotalBytes;
  final int? upPackets;
  final int? downPackets;

  static List<BaotaNetworkInterface> listFromJson(Object? value) {
    if (value is! Map) return const [];
    final result = <BaotaNetworkInterface>[];
    for (final entry in value.entries) {
      final raw = entry.value;
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      result.add(
        BaotaNetworkInterface(
          name: entry.key.toString(),
          upKb: baotaDouble(map['up']),
          downKb: baotaDouble(map['down']),
          upTotalBytes: baotaInt(map['upTotal']),
          downTotalBytes: baotaInt(map['downTotal']),
          upPackets: baotaInt(map['upPackets']),
          downPackets: baotaInt(map['downPackets']),
        ),
      );
    }
    return result;
  }
}

class BaotaDisk {
  const BaotaDisk({
    required this.path,
    this.totalGb,
    this.usedGb,
    this.freeGb,
    this.usedPercent,
  });

  final String path;
  final double? totalGb;
  final double? usedGb;
  final double? freeGb;
  final double? usedPercent;

  static List<BaotaDisk> listFromJson(Object? value) {
    return [
      for (final item in baotaObjectList(value))
        if (item.isNotEmpty) BaotaDisk._fromJson(item),
    ];
  }

  factory BaotaDisk._fromJson(Map<String, dynamic> json) {
    double? totalGb;
    double? usedGb;
    double? freeGb;
    double? usedPercent;

    // 新版本优先返回精确字节数：byte_size = [total, used, free]。
    final bytes = json['byte_size'];
    if (bytes is List) {
      totalGb = _bytesToGb(bytes.isNotEmpty ? baotaInt(bytes[0]) : null);
      usedGb = _bytesToGb(bytes.length > 1 ? baotaInt(bytes[1]) : null);
      freeGb = _bytesToGb(bytes.length > 2 ? baotaInt(bytes[2]) : null);
    }

    // 旧版本返回人类可读的容量数组：size = [total, used, avail, percent%]。
    final size = json['size'];
    if (size is List) {
      totalGb ??= baotaSizeToGb(size.isNotEmpty ? size[0] : null);
      usedGb ??= baotaSizeToGb(size.length > 1 ? size[1] : null);
      freeGb ??= baotaSizeToGb(size.length > 2 ? size[2] : null);
      if (size.length > 3) usedPercent = baotaPercent(size[3]);
    } else {
      // 兼容部分精简面板/旧测试：size/used/avail 为标量。
      totalGb ??= baotaSizeToGb(size);
    }

    usedGb ??= _sizeFrom(json['used']);
    freeGb ??= _sizeFrom(json['avail'] ?? json['free']);
    usedPercent ??= baotaFirstDouble(json, [
      'use',
      'usedPercent',
      'used_percent',
      'percent',
    ]);
    if (usedPercent == null &&
        totalGb != null &&
        usedGb != null &&
        totalGb > 0) {
      usedPercent = usedGb / totalGb * 100;
    }

    final path = baotaFirstString(json, ['path', 'name']);
    return BaotaDisk(
      path: path.isEmpty ? '/' : path,
      totalGb: totalGb,
      usedGb: usedGb,
      freeGb: freeGb,
      usedPercent: usedPercent?.clamp(0, 100).toDouble(),
    );
  }

  static double? _bytesToGb(int? value) {
    if (value == null || value <= 0) return null;
    return value / (1024 * 1024 * 1024);
  }

  /// 兼容 `["40.0", "0"]` 与标量两种历史返回形状。
  static double? _sizeFrom(Object? value) {
    if (value is List) {
      return baotaSizeToGb(value.isNotEmpty ? value.first : null);
    }
    return baotaSizeToGb(value);
  }
}
