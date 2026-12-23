import 'baota_parsing.dart';

int _intOf(Object? value) => baotaInt(value) ?? 0;

Map<String, dynamic> _unwrap(Map<String, dynamic> json, List<String> markers) {
  for (final key in ['data', 'msg']) {
    final value = json[key];
    if (value is Map) {
      final map = Map<String, dynamic>.from(value);
      if (markers.any(map.containsKey)) return map;
    }
  }
  return json;
}

List<String> _stringList(Object? value) {
  if (value is List) {
    return [
      for (final item in value)
        if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }
  if (value is String && value.trim().isNotEmpty) {
    return value
        .split(RegExp(r'[,\n]'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }
  return const [];
}

/// 防篡改变更统计。
class BaotaTamperCounts {
  const BaotaTamperCounts({
    required this.total,
    required this.create,
    required this.modify,
    required this.delete,
    required this.move,
  });

  final int total;
  final int create;
  final int modify;
  final int delete;
  final int move;

  static const empty = BaotaTamperCounts(
    total: 0,
    create: 0,
    modify: 0,
    delete: 0,
    move: 0,
  );

  factory BaotaTamperCounts.fromJson(Object? value) {
    if (value is! Map) {
      final count = baotaInt(value);
      if (count == null) return empty;
      return BaotaTamperCounts(
        total: count,
        create: 0,
        modify: 0,
        delete: 0,
        move: 0,
      );
    }
    final json = Map<String, dynamic>.from(value);
    return BaotaTamperCounts(
      total: _intOf(json['total']),
      create: _intOf(json['create']),
      modify: _intOf(json['modify']),
      delete: _intOf(json['delete']),
      move: _intOf(json['move']),
    );
  }
}

class BaotaTamperSite {
  const BaotaTamperSite({
    required this.siteName,
    required this.path,
    required this.enabled,
    required this.excludePaths,
    required this.protectExts,
    required this.counts,
  });

  final String siteName;
  final String path;
  final bool enabled;
  final List<String> excludePaths;
  final List<String> protectExts;
  final BaotaTamperCounts counts;

  factory BaotaTamperSite.fromJson(Map<String, dynamic> json) {
    final raw = _unwrap(json, const [
      'siteName',
      'site_name',
      'name',
      'path',
      'open',
    ]);
    return BaotaTamperSite(
      siteName: baotaFirstString(raw, ['siteName', 'site_name', 'name']),
      path: baotaFirstString(raw, ['path', 'sitePath']),
      enabled: baotaBool(raw['open']) ?? false,
      excludePaths: _stringList(raw['excludePath'] ?? raw['exclude_path']),
      protectExts: _stringList(raw['protectExt'] ?? raw['protect_ext']),
      counts: BaotaTamperCounts.fromJson(raw['total']),
    );
  }

  BaotaTamperSite copyWith({
    List<String>? excludePaths,
    List<String>? protectExts,
    bool? enabled,
  }) {
    return BaotaTamperSite(
      siteName: siteName,
      path: path,
      enabled: enabled ?? this.enabled,
      excludePaths: excludePaths ?? this.excludePaths,
      protectExts: protectExts ?? this.protectExts,
      counts: counts,
    );
  }
}

class BaotaTamperOverview {
  const BaotaTamperOverview({
    required this.serviceRunning,
    required this.sites,
    required this.counts,
  });

  final bool serviceRunning;
  final List<BaotaTamperSite> sites;
  final BaotaTamperCounts counts;

  int get protectedCount => sites.where((site) => site.enabled).length;

  factory BaotaTamperOverview.fromJson(Map<String, dynamic> json) {
    final raw = _unwrap(json, const ['open', 'sites', 'total']);
    final rawSites = raw['sites'];
    return BaotaTamperOverview(
      serviceRunning: baotaBool(raw['open']) ?? false,
      sites: [
        if (rawSites is List)
          for (final item in rawSites)
            if (item is Map)
              BaotaTamperSite.fromJson(Map<String, dynamic>.from(item)),
      ],
      counts: BaotaTamperCounts.fromJson(raw['total']),
    );
  }
}

class BaotaTamperLogEntry {
  const BaotaTamperLogEntry({
    required this.time,
    required this.type,
    required this.path,
    required this.detail,
  });

  final String time;
  final String type;
  final String path;
  final String detail;

  factory BaotaTamperLogEntry.fromJson(Object? value) {
    if (value is Map) {
      final json = Map<String, dynamic>.from(value);
      final time = baotaFirstString(json, [
        'time',
        'addtime',
        'date',
        'timestamp',
      ]);
      final type = baotaFirstString(json, [
        'type',
        'action',
        'event',
        'operation',
      ]);
      final path = baotaFirstString(json, ['path', 'file', 'filename', 'uri']);
      final rest = <String>[];
      json.forEach((key, item) {
        if (const {
          'time',
          'addtime',
          'date',
          'timestamp',
          'type',
          'action',
          'event',
          'operation',
          'path',
          'file',
          'filename',
          'uri',
        }.contains(key)) {
          return;
        }
        if (item == null || '$item'.trim().isEmpty) return;
        rest.add('$key: $item');
      });
      return BaotaTamperLogEntry(
        time: time,
        type: type,
        path: path,
        detail: rest.join('  '),
      );
    }
    return BaotaTamperLogEntry(
      time: '',
      type: '',
      path: '',
      detail: '$value',
    );
  }
}

class BaotaTamperSiteLogs {
  const BaotaTamperSiteLogs({
    required this.days,
    required this.selectedDay,
    required this.logs,
  });

  final List<String> days;
  final String selectedDay;
  final List<BaotaTamperLogEntry> logs;

  factory BaotaTamperSiteLogs.fromJson(Map<String, dynamic> json) {
    final raw = _unwrap(json, const ['days', 'logs', 'get_day']);
    final rawLogs = raw['logs'];
    return BaotaTamperSiteLogs(
      days: _stringList(raw['days']),
      selectedDay: baotaFirstString(raw, ['get_day', 'day']),
      logs: [
        if (rawLogs is List)
          for (final item in rawLogs) BaotaTamperLogEntry.fromJson(item),
      ],
    );
  }
}

class BaotaTamperOperationLog {
  const BaotaTamperOperationLog({required this.time, required this.log});

  final String time;
  final String log;

  factory BaotaTamperOperationLog.fromJson(Map<String, dynamic> json) {
    return BaotaTamperOperationLog(
      time: baotaFirstString(json, ['addtime', 'time', 'date']),
      log: baotaFirstString(json, ['log', 'msg', 'content']),
    );
  }
}
