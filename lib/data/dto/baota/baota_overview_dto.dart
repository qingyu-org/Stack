import 'baota_parsing.dart';

/// 宝塔系统状态。
///
/// `/system?action=GetSystemTotal` 与 `/system?action=GetDiskInfo` 的字段
/// 随面板版本变化：能读到就填充，读不到保持 `null`，界面显示“未知”。
class BaotaOverview {
  const BaotaOverview({
    this.system = '',
    this.hostname = '',
    this.cpuUsagePercent,
    this.cpuCores,
    this.memoryTotalMb,
    this.memoryUsedMb,
    this.memoryFreeMb,
    this.uptime = '',
    this.load1,
    this.load5,
    this.load15,
    this.disks = const [],
    this.networkUp,
    this.networkDown,
  });

  final String system;
  final String hostname;
  final double? cpuUsagePercent;
  final int? cpuCores;
  final int? memoryTotalMb;
  final int? memoryUsedMb;
  final int? memoryFreeMb;
  final String uptime;
  final double? load1;
  final double? load5;
  final double? load15;
  final List<BaotaDisk> disks;
  final int? networkUp;
  final int? networkDown;

  double? get memoryUsedPercent {
    final total = memoryTotalMb;
    final used = memoryUsedMb;
    if (total == null || used == null || total <= 0) return null;
    return (used / total * 100).clamp(0, 100).toDouble();
  }

  double? get primaryDiskUsedPercent =>
      disks.isEmpty ? null : disks.first.usedPercent;

  factory BaotaOverview.fromResponses(
    Map<String, dynamic> systemJson, {
    Object? diskJson,
    Object? networkJson,
  }) {
    final system = baotaString(systemJson['system']);
    final hostname = baotaString(
      systemJson['hostname'] ?? systemJson['hostName'],
    );

    final cpu = baotaFirstDouble(systemJson, [
      'cpuRealUsed',
      'cpuUsed',
      'cpuUsedPercent',
    ]);
    final memTotal = baotaFirstInt(systemJson, ['memTotal', 'memoryTotal']);
    final memFree = baotaFirstInt(systemJson, ['memFree', 'memoryFree']);
    final memUsed =
        baotaFirstInt(systemJson, ['memRealUsed', 'memUsed', 'memoryUsed']) ??
        ((memTotal != null && memFree != null) ? memTotal - memFree : null);

    final load = systemJson['load'] ?? systemJson['loadAverage'];
    double? load1, load5, load15;
    if (load is Map) {
      load1 = baotaFirstDouble(Map<String, dynamic>.from(load), ['one', '1']);
      load5 = baotaFirstDouble(Map<String, dynamic>.from(load), ['five', '5']);
      load15 = baotaFirstDouble(Map<String, dynamic>.from(load), [
        'fifteen',
        '15',
      ]);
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

    int? up;
    int? down;
    if (networkJson is Map) {
      final map = Map<String, dynamic>.from(networkJson);
      up = baotaFirstInt(map, ['up', 'upTotal', 'upload']);
      down = baotaFirstInt(map, ['down', 'downTotal', 'download']);
    }

    return BaotaOverview(
      system: system,
      hostname: hostname,
      cpuUsagePercent: cpu,
      cpuCores: baotaFirstInt(systemJson, ['cpuNum', 'cpuCores']),
      memoryTotalMb: memTotal,
      memoryUsedMb: memUsed,
      memoryFreeMb: memFree,
      uptime: baotaString(systemJson['time'] ?? systemJson['uptime']),
      load1: load1,
      load5: load5,
      load15: load15,
      disks: BaotaDisk.listFromJson(diskJson),
      networkUp: up,
      networkDown: down,
    );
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
    final list = baotaObjectList(value);
    return [
      for (final item in list)
        if (item.isNotEmpty) BaotaDisk._fromJson(item),
    ];
  }

  factory BaotaDisk._fromJson(Map<String, dynamic> json) {
    double? firstNumber(Object? value) {
      if (value is List && value.isNotEmpty) return baotaDouble(value.first);
      return baotaDouble(value);
    }

    final path = baotaFirstString(json, ['path', 'name']);
    final size = firstNumber(json['size']);
    final used = firstNumber(json['used']);
    final avail = firstNumber(json['avail'] ?? json['free']);
    var percent = baotaFirstDouble(json, ['use', 'usedPercent', 'percent']);
    if (percent == null && size != null && size > 0 && used != null) {
      percent = used / size * 100;
    }
    return BaotaDisk(
      path: path.isEmpty ? '/' : path,
      totalGb: size,
      usedGb: used,
      freeGb: avail,
      usedPercent: percent?.clamp(0, 100).toDouble(),
    );
  }
}
