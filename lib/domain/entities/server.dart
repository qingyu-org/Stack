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

  /// 主面板类型；旧数据没有该字段时按 1Panel 处理。
  ///
  /// 一台服务器可以同时启用 SSH、宝塔面板与 1Panel，这里保存主面板类型
  /// （1Panel > 宝塔 > SSH），用于旧代码和共享元数据的兼容读取；协议是否
  /// 启用请以 [sshEnabled]、[onePanelEnabled]、[baotaEnabled] 为准。
  PanelType panelType = PanelType.onePanel;

  /// SSH 登录用户名。
  String sshUsername = 'root';

  /// SSH 认证方式，具体密码/私钥保存在安全存储中。
  SshAuthType sshAuthType = SshAuthType.password;

  /// 首次连接时记录的主机密钥指纹（TOFU），后续连接必须一致。
  String sshHostKey = '';

  bool isHttps = false;

  bool allowInsecureConnections = false;

  int sortIndex = 0;

  /// 最近一次探测是否确认主面板为 1Panel 专业版。
  bool isPro = false;

  /// 面板产品名，例如 `1Panel`、`宝塔面板`。为空时按 [panelType] 推断。
  String panelProductName = '';

  /// 最近一次探测得到的主面板授权档位。旧数据按产品类型推断。
  PanelEdition panelEdition = PanelEdition.unknown;

  /// 用户手动覆盖主面板版本；默认自动探测。
  PanelEditionOverride editionOverride = PanelEditionOverride.auto;

  /// 专业版面板下的节点缓存。非专业版通常只有 `local`。
  List<PanelNode> nodes = const [];

  DateTime? proCheckedAt;

  /// 主面板版本号。
  String panelVersion = '';

  DateTime? createdAt;

  DateTime? updatedAt;

  DateTime? lastUsedAt;

  // --- Multi-protocol configuration ---------------------------------------
  //
  // Nullable backing fields keep legacy servers (created before a server
  // could enable multiple protocols) working: when a flag/port is absent we
  // fall back to the legacy single `panelType` / `port` / `isHttps` fields.

  bool? _sshEnabled;
  int? _sshPort;

  bool? _onePanelEnabled;
  int? _onePanelPort;
  bool? _onePanelIsHttps;
  bool? _onePanelAllowInsecureConnections;

  bool? _baotaEnabled;
  int? _baotaPort;
  bool? _baotaIsHttps;
  bool? _baotaAllowInsecureConnections;

  /// 宝塔 / 1Panel 各自的探测元数据，便于同一张卡片同时展示多个协议。
  PanelEdition onePanelPanelEdition = PanelEdition.unknown;
  String onePanelPanelVersion = '';
  bool onePanelIsPro = false;
  PanelEditionOverride _onePanelEditionOverride = PanelEditionOverride.auto;

  PanelEdition baotaPanelEdition = PanelEdition.unknown;
  String baotaPanelVersion = '';
  bool baotaIsPro = false;
  PanelEditionOverride _baotaEditionOverride = PanelEditionOverride.auto;

  bool get sshEnabled => _sshEnabled ?? panelType == PanelType.bareMetal;
  set sshEnabled(bool value) => _sshEnabled = value;

  int get sshPort =>
      _sshPort ?? (panelType == PanelType.bareMetal ? port : 22);
  set sshPort(int value) => _sshPort = value;

  bool get onePanelEnabled => _onePanelEnabled ?? panelType == PanelType.onePanel;
  set onePanelEnabled(bool value) => _onePanelEnabled = value;

  int get onePanelPort =>
      _onePanelPort ?? (panelType == PanelType.onePanel ? port : 10000);
  set onePanelPort(int value) => _onePanelPort = value;

  bool get onePanelIsHttps =>
      _onePanelIsHttps ?? (panelType == PanelType.onePanel && isHttps);
  set onePanelIsHttps(bool value) => _onePanelIsHttps = value;

  bool get onePanelAllowInsecureConnections =>
      _onePanelAllowInsecureConnections ??
      (panelType == PanelType.onePanel && allowInsecureConnections);
  set onePanelAllowInsecureConnections(bool value) =>
      _onePanelAllowInsecureConnections = value;

  bool get baotaEnabled => _baotaEnabled ?? panelType == PanelType.baota;
  set baotaEnabled(bool value) => _baotaEnabled = value;

  int get baotaPort =>
      _baotaPort ?? (panelType == PanelType.baota ? port : 8888);
  set baotaPort(int value) => _baotaPort = value;

  bool get baotaIsHttps =>
      _baotaIsHttps ?? (panelType == PanelType.baota && isHttps);
  set baotaIsHttps(bool value) => _baotaIsHttps = value;

  bool get baotaAllowInsecureConnections =>
      _baotaAllowInsecureConnections ??
      (panelType == PanelType.baota && allowInsecureConnections);
  set baotaAllowInsecureConnections(bool value) =>
      _baotaAllowInsecureConnections = value;

  PanelEditionOverride get onePanelEditionOverride =>
      _onePanelEditionOverride != PanelEditionOverride.auto
      ? _onePanelEditionOverride
      : (panelType == PanelType.onePanel
            ? editionOverride
            : PanelEditionOverride.auto);
  set onePanelEditionOverride(PanelEditionOverride value) =>
      _onePanelEditionOverride = value;

  PanelEditionOverride get baotaEditionOverride =>
      _baotaEditionOverride != PanelEditionOverride.auto
      ? _baotaEditionOverride
      : (panelType == PanelType.baota
            ? editionOverride
            : PanelEditionOverride.auto);
  set baotaEditionOverride(PanelEditionOverride value) =>
      _baotaEditionOverride = value;

  /// 当前启用的连接方式，按界面展示顺序排列：SSH、宝塔面板、1Panel。
  List<PanelType> get enabledPanelTypes => [
    if (sshEnabled) PanelType.bareMetal,
    if (baotaEnabled) PanelType.baota,
    if (onePanelEnabled) PanelType.onePanel,
  ];

  /// 主面板类型；用于兼容仍按单一类型读取的旧逻辑。
  PanelType get primaryPanelType {
    if (onePanelEnabled) return PanelType.onePanel;
    if (baotaEnabled) return PanelType.baota;
    return PanelType.bareMetal;
  }

  int get primaryPort => switch (primaryPanelType) {
    PanelType.onePanel => onePanelPort,
    PanelType.baota => baotaPort,
    PanelType.bareMetal => sshPort,
  };

  bool get primaryIsHttps => switch (primaryPanelType) {
    PanelType.onePanel => onePanelIsHttps,
    PanelType.baota => baotaIsHttps,
    PanelType.bareMetal => false,
  };

  bool get primaryAllowInsecureConnections => switch (primaryPanelType) {
    PanelType.onePanel => onePanelAllowInsecureConnections,
    PanelType.baota => baotaAllowInsecureConnections,
    PanelType.bareMetal => false,
  };

  /// 是否仅为纯 SSH 服务器（保留旧语义）。
  bool get isSshServer => primaryPanelType == PanelType.bareMetal;

  bool get isBaota => primaryPanelType == PanelType.baota;

  /// 当前是否按主面板的专业版展示。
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

  /// 自动探测出的主面板授权档位；旧数据只有 [isPro] 时按产品给出默认档位。
  PanelEdition get resolvedPanelEdition {
    if (panelEdition != PanelEdition.unknown) return panelEdition;
    if (isPro) return PanelEdition.pro;
    return switch (panelType) {
      PanelType.onePanel => PanelEdition.community,
      PanelType.baota => PanelEdition.basic,
      PanelType.bareMetal => PanelEdition.unknown,
    };
  }

  /// 实际展示的主面板档位（考虑用户覆盖）。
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

  /// 指定连接方式展示的授权档位。
  PanelEdition effectiveEditionFor(PanelType type) {
    if (type == PanelType.bareMetal) return PanelEdition.unknown;
    if (type == primaryPanelType) return effectivePanelEdition;
    final isBaotaType = type == PanelType.baota;
    final stored = isBaotaType ? baotaPanelEdition : onePanelPanelEdition;
    final override = isBaotaType
        ? baotaEditionOverride
        : onePanelEditionOverride;
    return switch (override) {
      PanelEditionOverride.pro => PanelEdition.pro,
      PanelEditionOverride.enterprise =>
        isBaotaType ? PanelEdition.enterprise : PanelEdition.pro,
      PanelEditionOverride.community =>
        isBaotaType ? PanelEdition.basic : PanelEdition.community,
      PanelEditionOverride.auto =>
        stored != PanelEdition.unknown
            ? stored
            : (isBaotaType ? PanelEdition.basic : PanelEdition.community),
    };
  }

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
    final addressPort = primaryPort;
    if (value.contains(':')) return '[$value]:$addressPort';
    return '$value:$addressPort';
  }

  /// 1Panel 面板根地址。
  Uri get onePanelBaseUrl => Uri.parse(
    buildServerBaseUrl(
      host: host,
      port: onePanelPort,
      isHttps: onePanelIsHttps,
    ),
  );

  /// 宝塔面板根地址。
  Uri get baotaBaseUrl => Uri.parse(
    buildServerBaseUrl(host: host, port: baotaPort, isHttps: baotaIsHttps),
  );

  /// 主面板根地址（兼容旧调用方）。
  Uri get baseUrl => switch (primaryPanelType) {
    PanelType.onePanel => onePanelBaseUrl,
    PanelType.baota => baotaBaseUrl,
    PanelType.bareMetal => Uri.parse(
      buildServerBaseUrl(host: host, port: sshPort, isHttps: false),
    ),
  };

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'syncId': syncId,
      'name': name,
      'host': host,
      'port': port,
      'panelType': panelType.storageName,
      'sshEnabled': sshEnabled,
      'sshPort': sshPort,
      'onePanelEnabled': onePanelEnabled,
      'onePanelPort': onePanelPort,
      'onePanelIsHttps': onePanelIsHttps,
      'onePanelAllowInsecureConnections': onePanelAllowInsecureConnections,
      'baotaEnabled': baotaEnabled,
      'baotaPort': baotaPort,
      'baotaIsHttps': baotaIsHttps,
      'baotaAllowInsecureConnections': baotaAllowInsecureConnections,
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
      'onePanelPanelEdition': onePanelPanelEdition.storageName,
      'onePanelPanelVersion': onePanelPanelVersion,
      'onePanelIsPro': onePanelIsPro,
      'onePanelEditionOverride': _onePanelEditionOverride.storageName,
      'baotaPanelEdition': baotaPanelEdition.storageName,
      'baotaPanelVersion': baotaPanelVersion,
      'baotaIsPro': baotaIsPro,
      'baotaEditionOverride': _baotaEditionOverride.storageName,
      'nodes': [for (final node in nodes) node.toJson()],
      'proCheckedAt': proCheckedAt?.toIso8601String(),
      'panelVersion': panelVersion,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'lastUsedAt': lastUsedAt?.toIso8601String(),
    };
  }

  static Server fromJson(Map<String, Object?> json) {
    final server = Server()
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
      ..onePanelPanelEdition = PanelEdition.fromName(
        json['onePanelPanelEdition'] as String?,
      )
      ..onePanelPanelVersion = json['onePanelPanelVersion'] as String? ?? ''
      ..onePanelIsPro = json['onePanelIsPro'] == true
      .._onePanelEditionOverride = PanelEditionOverride.fromName(
        json['onePanelEditionOverride'] as String?,
      )
      ..baotaPanelEdition = PanelEdition.fromName(
        json['baotaPanelEdition'] as String?,
      )
      ..baotaPanelVersion = json['baotaPanelVersion'] as String? ?? ''
      ..baotaIsPro = json['baotaIsPro'] == true
      .._baotaEditionOverride = PanelEditionOverride.fromName(
        json['baotaEditionOverride'] as String?,
      )
      ..nodes = _nodesValue(json['nodes'])
      ..proCheckedAt = _dateTimeValue(json['proCheckedAt'])
      ..panelVersion = json['panelVersion'] as String? ?? ''
      ..createdAt = _dateTimeValue(json['createdAt'])
      ..updatedAt = _dateTimeValue(json['updatedAt'])
      ..lastUsedAt = _dateTimeValue(json['lastUsedAt']);

    if (json.containsKey('sshEnabled')) {
      server.sshEnabled = json['sshEnabled'] == true;
    }
    if (json.containsKey('onePanelEnabled')) {
      server.onePanelEnabled = json['onePanelEnabled'] == true;
    }
    if (json.containsKey('baotaEnabled')) {
      server.baotaEnabled = json['baotaEnabled'] == true;
    }
    if (json['sshPort'] is num) server.sshPort = _intValue(json['sshPort']);
    if (json['onePanelPort'] is num) {
      server.onePanelPort = _intValue(json['onePanelPort']);
    }
    if (json['onePanelIsHttps'] is bool) {
      server.onePanelIsHttps = json['onePanelIsHttps'] == true;
    }
    if (json['onePanelAllowInsecureConnections'] is bool) {
      server.onePanelAllowInsecureConnections =
          json['onePanelAllowInsecureConnections'] == true;
    }
    if (json['baotaPort'] is num) {
      server.baotaPort = _intValue(json['baotaPort']);
    }
    if (json['baotaIsHttps'] is bool) {
      server.baotaIsHttps = json['baotaIsHttps'] == true;
    }
    if (json['baotaAllowInsecureConnections'] is bool) {
      server.baotaAllowInsecureConnections =
          json['baotaAllowInsecureConnections'] == true;
    }
    return server;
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
