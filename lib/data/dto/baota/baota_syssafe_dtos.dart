import 'baota_parsing.dart';

Map<String, dynamic> _unwrap(Map<String, dynamic> json) {
  for (final key in ['data', 'msg']) {
    final value = json[key];
    if (value is Map) return Map<String, dynamic>.from(value);
  }
  return json;
}

class BaotaSysSafeItem {
  const BaotaSysSafeItem({
    required this.key,
    required this.name,
    required this.description,
    required this.enabled,
  });

  final String key;
  final String name;
  final String description;
  final bool enabled;

  factory BaotaSysSafeItem.fromJson(Map<String, dynamic> json) {
    final key = baotaFirstString(json, ['key', 'name']);
    return BaotaSysSafeItem(
      key: key,
      name: baotaFirstString(json, ['name', 'title', 'key']),
      description: baotaFirstString(json, ['ps', 'description', 'desc']),
      enabled: baotaBool(json['open']) ?? false,
    );
  }
}

class BaotaSysSafeStatus {
  const BaotaSysSafeStatus({required this.enabled, required this.items});

  final bool enabled;
  final List<BaotaSysSafeItem> items;

  int get enabledCount => items.where((item) => item.enabled).length;

  factory BaotaSysSafeStatus.fromJson(Map<String, dynamic> json) {
    final raw = _unwrap(json);
    final rawList = raw['list'];
    return BaotaSysSafeStatus(
      enabled: baotaBool(raw['open']) ?? false,
      items: [
        if (rawList is List)
          for (final item in rawList)
            if (item is Map)
              BaotaSysSafeItem.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }
}

class BaotaSysSafePath {
  const BaotaSysSafePath({
    required this.path,
    required this.chattr,
    required this.sMode,
    required this.dMode,
    required this.state,
  });

  final String path;

  /// `i` 只读，`a` 追加。
  final String chattr;
  final String sMode;
  final String dMode;
  final bool state;

  factory BaotaSysSafePath.fromJson(Map<String, dynamic> json) {
    return BaotaSysSafePath(
      path: baotaFirstString(json, ['path', 'file']),
      chattr: baotaFirstString(json, ['chattr', 'mode']),
      sMode: baotaFirstString(json, ['s_mode', 'sMode']),
      dMode: baotaFirstString(json, ['d_mode', 'dMode']),
      state: baotaBool(json['state']) ?? false,
    );
  }
}

class BaotaSysSafeConfig {
  const BaotaSysSafeConfig({required this.name, required this.paths});

  final String name;
  final List<BaotaSysSafePath> paths;

  factory BaotaSysSafeConfig.fromJson(Map<String, dynamic> json) {
    final raw = _unwrap(json);
    final rawPaths = raw['paths'];
    return BaotaSysSafeConfig(
      name: baotaFirstString(raw, ['name', 'title']),
      paths: [
        if (rawPaths is List)
          for (final item in rawPaths)
            if (item is Map)
              BaotaSysSafePath.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }
}

class BaotaSysSshConfig {
  const BaotaSysSshConfig({
    required this.cycle,
    required this.limit,
    required this.limitCount,
  });

  final int cycle;
  final int limit;
  final int limitCount;

  factory BaotaSysSshConfig.fromJson(Map<String, dynamic> json) {
    final raw = _unwrap(json);
    return BaotaSysSshConfig(
      cycle: baotaInt(raw['cycle']) ?? 0,
      limit: baotaInt(raw['limit']) ?? 0,
      limitCount: baotaInt(raw['limit_count'] ?? raw['limitCount']) ?? 0,
    );
  }
}

class BaotaSysSshLimit {
  const BaotaSysSshLimit({required this.address, required this.end});

  final String address;

  /// 面板返回的到期时间戳/时间文本；为空字符串表示手动解封。
  final String end;

  factory BaotaSysSshLimit.fromJson(Map<String, dynamic> json) {
    return BaotaSysSshLimit(
      address: baotaFirstString(json, ['address', 'ip']),
      end: baotaFirstString(json, ['end', 'endtime', 'time']),
    );
  }
}
