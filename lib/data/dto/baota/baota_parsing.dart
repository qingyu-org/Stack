/// 宝塔面板 API 的容错解析工具。
///
/// 宝塔不同版本会把数字返回为 int、double 或字符串，也会把列表包在
/// `data`、`list`、`items` 等不同字段里。领域模型只在字段确实存在时填充，
/// 缺失值保持 `null`，避免把「读不到」误报成 0。
library;

String baotaString(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  if (value is String) return value;
  return value.toString();
}

int? baotaInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

double? baotaDouble(Object? value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

bool? baotaBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == '1' || normalized == 'true' || normalized == 'yes') {
      return true;
    }
    if (normalized == '0' || normalized == 'false' || normalized == 'no') {
      return false;
    }
  }
  return null;
}

/// 从可能被 `data` / `list` / `items` 包裹的响应中取出原始列表。
///
/// 宝塔不同接口的包裹字段不同：站点/数据库用 `data`，Docker 用
/// `container_list`，计划任务有时直接返回数组。这里统一展开。
List<Object?> baotaRawList(Object? value) {
  Object? current = value;
  for (var depth = 0; depth < 3 && current is Map; depth++) {
    final map = Map<String, dynamic>.from(current);
    Object? next;
    for (final key in [
      'data',
      'list',
      'items',
      'containers',
      'container_list',
      'sites',
      'databases',
      'rows',
      'result',
    ]) {
      if (map[key] != null) {
        next = map[key];
        break;
      }
    }
    if (next == null) break;
    current = next;
  }
  return current is List ? current : const [];
}

/// 从可能被 `data` / `list` / `items` 包裹的响应中取出对象列表。
List<Map<String, dynamic>> baotaObjectList(Object? value) {
  return [
    for (final item in baotaRawList(value))
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

/// 把 `8.3G` / `512M` / `1.5T` / `40%` 之类的面板字符串换算成 GB。
///
/// 返回 `null` 表示无法识别，调用方应显示“未知”而不是 0。
double? baotaSizeToGb(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  final match = RegExp(
    r'^([\d.]+)\s*([kmgtp]?)(i?b)?$',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final amount = double.tryParse(match.group(1)!);
  if (amount == null) return null;
  final unit = (match.group(2) ?? '').toLowerCase();
  return switch (unit) {
    'k' => amount / (1024 * 1024),
    'm' => amount / 1024,
    'g' || '' => amount,
    't' => amount * 1024,
    'p' => amount * 1024 * 1024,
    _ => amount,
  };
}

/// 面板 `<百分比>` 字符串（如 `49%`）转数字。
double? baotaPercent(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) {
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(value);
    return match == null ? null : double.tryParse(match.group(1)!);
  }
  return null;
}

int? baotaTotal(Object? value) {
  if (value is Map) {
    for (final key in ['count', 'total', 'pageSize']) {
      final parsed = baotaInt(value[key]);
      if (parsed != null) return parsed;
    }
  }
  return null;
}

String baotaFirstString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    if (value is num || value is bool) return value.toString();
  }
  return '';
}

int? baotaFirstInt(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = baotaInt(json[key]);
    if (value != null) return value;
  }
  return null;
}

double? baotaFirstDouble(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = baotaDouble(json[key]);
    if (value != null) return value;
  }
  return null;
}
