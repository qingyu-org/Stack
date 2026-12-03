import 'baota_parsing.dart';

/// 宝塔文件管理 DTO。
///
/// `/files?action=GetDir` 返回的目录项不是 JSON 对象，而是分号分隔的字符串：
/// `名称;大小;修改时间;权限;所有者;链接;下载ID;...`。这里集中解析，避免
/// UI 层了解面板格式。
class BaotaFileEntry {
  const BaotaFileEntry({
    required this.name,
    required this.path,
    required this.isDirectory,
    required this.size,
    required this.modifiedAt,
    this.permissions = '',
    this.owner = '',
    this.link = '',
  });

  final String name;
  final String path;
  final bool isDirectory;
  final int size;
  final DateTime? modifiedAt;
  final String permissions;
  final String owner;

  /// 符号链接目标；普通文件为空。
  final String link;

  bool get isLink => link.isNotEmpty;

  factory BaotaFileEntry.parse(
    String raw, {
    required String parentPath,
    required bool isDirectory,
  }) {
    final parts = raw.split(';');
    final name = parts.isNotEmpty ? parts[0] : '';
    final size = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final mtime = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
    return BaotaFileEntry(
      name: name,
      path: _join(parentPath, name),
      isDirectory: isDirectory,
      size: size,
      modifiedAt: mtime > 0
          ? DateTime.fromMillisecondsSinceEpoch(mtime * 1000)
          : null,
      permissions: parts.length > 3 ? parts[3] : '',
      owner: parts.length > 4 ? parts[4] : '',
      link: parts.length > 5 ? parts[5] : '',
    );
  }

  static String _join(String parent, String name) {
    if (parent.isEmpty || parent == '/') return '/$name';
    return '${parent.replaceAll(RegExp(r'/+$'), '')}/$name';
  }
}

class BaotaFileList {
  const BaotaFileList({
    required this.path,
    required this.directories,
    required this.files,
  });

  final String path;
  final List<BaotaFileEntry> directories;
  final List<BaotaFileEntry> files;

  List<BaotaFileEntry> get entries => [...directories, ...files];

  factory BaotaFileList.fromJson(Map<String, dynamic> json) {
    final path = json['PATH']?.toString().trim() ?? '';
    return BaotaFileList(
      path: path.isEmpty ? '/' : path,
      directories: [
        for (final item in (json['DIR'] as List? ?? const []))
          if (item is String)
            BaotaFileEntry.parse(item, parentPath: path, isDirectory: true),
      ],
      files: [
        for (final item in (json['FILES'] as List? ?? const []))
          if (item is String)
            BaotaFileEntry.parse(item, parentPath: path, isDirectory: false),
      ],
    );
  }
}

class BaotaFileBody {
  const BaotaFileBody({
    required this.data,
    required this.size,
    this.encoding = 'utf-8',
    this.onlyRead = false,
    this.stMtime,
    this.message = '',
  });

  final String data;
  final int size;
  final String encoding;
  final bool onlyRead;

  /// 面板记录的文件修改时间（秒），保存时用于检测并发修改。
  final int? stMtime;
  final String message;

  factory BaotaFileBody.fromJson(Map<String, dynamic> json) {
    return BaotaFileBody(
      data: json['data']?.toString() ?? '',
      size: int.tryParse(json['size']?.toString() ?? '') ?? 0,
      encoding: json['encoding']?.toString() ?? 'utf-8',
      onlyRead: json['only_read'] == true || json['only_read'] == 1,
      stMtime: int.tryParse(json['st_mtime']?.toString() ?? ''),
      message: json['msg']?.toString() ?? '',
    );
  }
}

/// 宝塔文件回收站中的一项。
class BaotaRecycleItem {
  const BaotaRecycleItem({
    required this.rname,
    required this.originalPath,
    required this.name,
    required this.isDirectory,
    this.size = 0,
    this.deletedAt,
  });

  /// 面板回收站内部名称，恢复时作为 `path` 提交。
  final String rname;
  final String originalPath;
  final String name;
  final bool isDirectory;
  final int size;
  final DateTime? deletedAt;

  factory BaotaRecycleItem.fromJson(Map<String, dynamic> json) {
    final time = int.tryParse('${json['time'] ?? ''}') ?? 0;
    return BaotaRecycleItem(
      rname: '${json['rname'] ?? ''}',
      originalPath: '${json['dname'] ?? ''}',
      name: '${json['name'] ?? ''}',
      isDirectory: json['is_dir'] == true || json['is_dir'] == 1,
      size: int.tryParse('${json['size'] ?? ''}') ?? 0,
      deletedAt: time > 0
          ? DateTime.fromMillisecondsSinceEpoch(time * 1000)
          : null,
    );
  }

  static List<BaotaRecycleItem> listFromJson(Object? value) => [
    for (final item in baotaObjectList(value)) BaotaRecycleItem.fromJson(item),
  ];
}

/// 回收站快照：开关状态与当前条目。
class BaotaRecycleBin {
  const BaotaRecycleBin({required this.items, this.enabled});

  final List<BaotaRecycleItem> items;

  /// `null` 表示面板没有返回开关状态。
  final bool? enabled;

  factory BaotaRecycleBin.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    return BaotaRecycleBin(
      items: BaotaRecycleItem.listFromJson(json),
      enabled: status is bool ? status : null,
    );
  }
}
