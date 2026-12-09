/// 宝塔系统防火墙状态（`/firewall?action=GetSshInfo`）。
class BaotaFirewallStatus {
  const BaotaFirewallStatus({
    required this.sshPort,
    required this.sshEnabled,
    required this.pingEnabled,
    required this.firewallEnabled,
  });

  final int sshPort;
  final bool sshEnabled;
  final bool pingEnabled;
  final bool firewallEnabled;

  factory BaotaFirewallStatus.fromJson(Map<String, dynamic> json) {
    return BaotaFirewallStatus(
      sshPort: _int(json['port']),
      sshEnabled: _bool(json['status']),
      pingEnabled: _bool(json['ping']),
      firewallEnabled: _bool(json['firewall_status']),
    );
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  static bool _bool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = '${value ?? ''}'.toLowerCase();
    return text == 'true' || text == '1';
  }
}

/// 防火墙页一次加载的状态 + 规则。
class BaotaFirewallSnapshot {
  const BaotaFirewallSnapshot({required this.status, required this.rules});

  final BaotaFirewallStatus status;
  final List<BaotaFirewallRule> rules;
}

/// 一条放行端口记录（`/data?action=getData&table=firewall`）。
class BaotaFirewallRule {
  const BaotaFirewallRule({
    required this.id,
    required this.port,
    required this.remark,
    required this.addTime,
    this.rawType = '',
    this.allowed = true,
  });

  final String id;

  /// 端口或 IP/网段；面板把两类规则放在同一张表的 `port` 字段里。
  final String port;
  final String remark;
  final String addTime;

  /// 面板原始 `types` / `type` 字段，用于区分放行与拒绝。
  final String rawType;
  final bool allowed;

  bool get isIpRule =>
      port.contains('/') ||
      port.contains('.') ||
      (port.contains(':') && !port.contains('-'));

  factory BaotaFirewallRule.fromJson(Map<String, dynamic> json) {
    final rawType = '${json['types'] ?? json['type'] ?? ''}'.trim();
    final normalized = rawType.toLowerCase();
    return BaotaFirewallRule(
      id: '${json['id'] ?? ''}',
      port:
          '${json['port'] ?? json['address'] ?? json['ip'] ?? ''}'.trim(),
      remark: '${json['ps'] ?? json['remark'] ?? ''}'.trim(),
      addTime: '${json['addtime'] ?? ''}'.trim(),
      rawType: rawType,
      allowed: !(normalized == '1' ||
          normalized == '3' ||
          normalized == 'drop' ||
          normalized == 'deny' ||
          normalized == 'reject'),
    );
  }
}

/// 宝塔 SSH 安全配置（`/ssh_security?action=get_config`）。
class BaotaSshConfig {
  const BaotaSshConfig({
    required this.passwordLogin,
    required this.pubkeyLogin,
    required this.rsaAuth,
    required this.rootLoginType,
    required this.rootLoginTypes,
  });

  final bool passwordLogin;
  final bool pubkeyLogin;
  final bool rsaAuth;

  /// `yes` / `no` / `without-password` / `forced-commands-only`。
  final String rootLoginType;
  final Map<String, String> rootLoginTypes;

  factory BaotaSshConfig.fromJson(Map<String, dynamic> json) {
    final rawTypes = json['root_login_types'];
    return BaotaSshConfig(
      passwordLogin: '${json['password'] ?? ''}'.toLowerCase() != 'no',
      pubkeyLogin: '${json['pubkey'] ?? ''}'.toLowerCase() == 'yes',
      rsaAuth: '${json['rsa_auth'] ?? ''}'.toLowerCase() != 'no',
      rootLoginType: '${json['root_login_type'] ?? 'yes'}'.trim(),
      rootLoginTypes: rawTypes is Map
          ? {
              for (final entry in rawTypes.entries)
                '${entry.key}': '${entry.value}',
            }
          : const {},
    );
  }
}

/// SSH 安全检测项（`/ssh_security?action=san_ssh_security`）。
class BaotaSshScanItem {
  const BaotaSshScanItem({
    required this.name,
    required this.harm,
    required this.repaired,
    required this.suggestion,
  });

  final String name;
  final String harm;
  final bool repaired;
  final String suggestion;

  factory BaotaSshScanItem.fromJson(Map<String, dynamic> json) {
    return BaotaSshScanItem(
      name: '${json['name'] ?? ''}'.trim(),
      harm: '${json['harm'] ?? ''}'.trim(),
      repaired: '${json['repaired'] ?? ''}' == '1',
      suggestion: '${json['Suggestions'] ?? json['suggestions'] ?? ''}'.trim(),
    );
  }
}

/// 系统监控里的一块网卡实时速率。
class BaotaNetworkInterface {
  const BaotaNetworkInterface({
    required this.name,
    required this.upBytesPerSecond,
    required this.downBytesPerSecond,
    required this.upTotalBytes,
    required this.downTotalBytes,
  });

  final String name;
  final double upBytesPerSecond;
  final double downBytesPerSecond;
  final int upTotalBytes;
  final int downTotalBytes;

  factory BaotaNetworkInterface.fromJson(
    String name,
    Map<String, dynamic> json,
  ) {
    return BaotaNetworkInterface(
      name: name,
      upBytesPerSecond: _double(json['up']) * 1024,
      downBytesPerSecond: _double(json['down']) * 1024,
      upTotalBytes: _int(json['upTotal']),
      downTotalBytes: _int(json['downTotal']),
    );
  }

  static double _double(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0;
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }
}
