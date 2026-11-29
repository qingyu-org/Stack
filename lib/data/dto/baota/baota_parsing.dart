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

/// 从可能被 `data` / `list` / `items` 包裹的响应中取出对象列表。
List<Map<String, dynamic>> baotaObjectList(Object? value) {
  Object? current = value;
  for (var depth = 0; depth < 3 && current is Map; depth++) {
    final map = Map<String, dynamic>.from(current);
    Object? next;
    for (final key in ['data', 'list', 'items', 'containers', 'sites']) {
      if (map[key] != null) {
        next = map[key];
        break;
      }
    }
    if (next == null) break;
    current = next;
  }
  if (current is List) {
    return [
      for (final item in current)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }
  return const [];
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
