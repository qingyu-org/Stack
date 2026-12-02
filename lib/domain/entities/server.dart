import '../../core/utils/server_host_normalizer.dart';
import 'panel_edition.dart';
import 'panel_node.dart';
import 'panel_type.dart';
import 'ssh_credentials.dart';

/// 用户对面板版本的覆盖设置。
///
/// 1Panel 专业版才有 `/core/nodes/list` 等接口；自动探测失败时，用户可以
/// 手动强制显示专业版入口（接口不可用时页面会给出明确提示）。
enum PanelEditionOverride {
  auto('auto'),
  pro('pro'),
  enterprise('enterprise'),
  community('community');

  const PanelEditionOverride(this.storageName);

  final String storageName;

  static PanelEditionOverride fromName(String? name) {
    return values.firstWhere(
      (value) => value.storageName == name,
      orElse: () => PanelEditionOverride.auto,
    );
  }
}

class Server {
  int id = 0;

  String syncId = '';

  String? name;

  late String host;

  late int port;

  /// 面板类型；旧数据没有该字段时按 1Panel 处理。
  PanelType panelType = PanelType.onePanel;

  /// 纯 SSH 服务器的登录用户名。
  String sshUsername = 'root';

  /// SSH 认证方式，具体密码/私钥保存在安全存储中。
  SshAuthType sshAuthType = SshAuthType.password;

  /// 首次连接时记录的主机密钥指纹（TOFU），后续连接必须一致。
  String sshHostKey = '';

  bool get isSshServer => panelType == PanelType.bareMetal;

  bool isHttps = false;

  bool allowInsecureConnections = false;

  int sortIndex = 0;

  /// 最近一次探测是否确认面板为 1Panel 专业版。
  bool isPro = false;

  /// 面板产品名，例如 `1Panel`、`宝塔面板`。为空时按 [panelType] 推断。
  String panelProductName = '';

  /// 最近一次探测得到的授权档位。旧数据按产品类型推断。
  PanelEdition panelEdition = PanelEdition.unknown;

  /// 用户手动覆盖面板版本；默认自动探测。
  PanelEditionOverride editionOverride = PanelEditionOverride.auto;

  /// 专业版面板下的节点缓存。非专业版通常只有 `local`。
  List<PanelNode> nodes = const [];

  DateTime? proCheckedAt;

  String panelVersion = '';

  DateTime? createdAt;

  DateTime? updatedAt;

  DateTime? lastUsedAt;

  /// 当前是否按专业版展示。
  bool get isProActive {
    if (isSshServer) return false;
    return switch (editionOverride) {
      PanelEditionOverride.pro => true,
      PanelEditionOverride.enterprise => true,
      PanelEditionOverride.community => false,
      PanelEditionOverride.auto => isPro,
    };
  }

  bool get hasChildNodes => nodes.any((node) => !node.isLocal);

  /// 面板产品名；旧数据没有缓存时按类型推断。
  String get resolvedPanelProductName {
    if (panelProductName.trim().isNotEmpty) return panelProductName.trim();
    return switch (panelType) {
      PanelType.onePanel => '1Panel',
      PanelType.baota => '宝塔面板',
      PanelType.bareMetal => 'SSH',
    };
  }

  /// 自动探测出的授权档位；旧数据只有 [isPro] 时按产品给出默认档位。
  PanelEdition get resolvedPanelEdition {
    if (panelEdition != PanelEdition.unknown) return panelEdition;
    if (isPro) return PanelEdition.pro;
    return switch (panelType) {
      PanelType.onePanel => PanelEdition.community,
      PanelType.baota => PanelEdition.basic,
      PanelType.bareMetal => PanelEdition.unknown,
    };
  }

  /// 实际展示的档位（考虑用户覆盖）。
  PanelEdition get effectivePanelEdition {
    if (isSshServer) return PanelEdition.unknown;
    return switch (editionOverride) {
      PanelEditionOverride.pro => PanelEdition.pro,
      PanelEditionOverride.enterprise => PanelEdition.enterprise,
      PanelEditionOverride.community =>
        panelType == PanelType.baota
            ? PanelEdition.basic
            : PanelEdition.community,
      PanelEditionOverride.auto => resolvedPanelEdition,
    };
  }

  bool get isBaota => panelType == PanelType.baota;

  PanelNode? nodeByName(String name) {
    for (final node in nodes) {
      if (node.name == name) return node;
    }
    return null;
  }

  String get displayName {
    if (name != null && name!.isNotEmpty) {
      return name!;
    }
    return displayAddress;
  }

  /// `host:port`，IPv6 自动加方括号，便于展示与复制。
  String get displayAddress {
    final value = host.trim();
    if (value.contains(':')) return '[$value]:$port';
    return '$value:$port';
  }

  Uri get baseUrl =>
      Uri.parse(buildServerBaseUrl(host: host, port: port, isHttps: isHttps));

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'syncId': syncId,
      'name': name,
      'host': host,
      'port': port,
      'panelType': panelType.storageName,
      'sshUsername': sshUsername,
      'sshAuthType': sshAuthType.storageName,
      'sshHostKey': sshHostKey,
      'isHttps': isHttps,
      'allowInsecureConnections': allowInsecureConnections,
      'sortIndex': sortIndex,
      'isPro': isPro,
      'panelProductName': panelProductName,
      'panelEdition': panelEdition.storageName,
      'editionOverride': editionOverride.storageName,
      'nodes': [for (final node in nodes) node.toJson()],
      'proCheckedAt': proCheckedAt?.toIso8601String(),
      'panelVersion': panelVersion,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'lastUsedAt': lastUsedAt?.toIso8601String(),
    };
  }

  static Server fromJson(Map<String, Object?> json) {
    return Server()
      ..id = _intValue(json['id'])
      ..syncId = json['syncId'] as String? ?? ''
      ..name = json['name'] as String?
      ..host = json['host'] as String
      ..port = _intValue(json['port'])
      ..panelType = PanelType.fromName(json['panelType'] as String?)
      ..sshUsername = json['sshUsername'] as String? ?? 'root'
      ..sshAuthType = SshAuthType.fromName(json['sshAuthType'] as String?)
      ..sshHostKey = json['sshHostKey'] as String? ?? ''
      ..isHttps = json['isHttps'] == true
      ..allowInsecureConnections = json['allowInsecureConnections'] == true
      ..sortIndex = _intValue(json['sortIndex'])
      ..isPro = json['isPro'] == true
      ..panelProductName = json['panelProductName'] as String? ?? ''
      ..panelEdition = PanelEdition.fromName(json['panelEdition'] as String?)
      ..editionOverride = PanelEditionOverride.fromName(
        json['editionOverride'] as String?,
      )
      ..nodes = _nodesValue(json['nodes'])
      ..proCheckedAt = _dateTimeValue(json['proCheckedAt'])
      ..panelVersion = json['panelVersion'] as String? ?? ''
      ..createdAt = _dateTimeValue(json['createdAt'])
      ..updatedAt = _dateTimeValue(json['updatedAt'])
      ..lastUsedAt = _dateTimeValue(json['lastUsedAt']);
  }

  static List<PanelNode> _nodesValue(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map) PanelNode.fromJson(Map<String, Object?>.from(item)),
    ];
  }

  static int _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static DateTime? _dateTimeValue(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }
}
