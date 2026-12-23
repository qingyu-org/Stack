import 'panel_probe_result.dart';
import 'server.dart';
import 'ssh_credentials.dart';

/// 一台服务器上同时启用的连接方式及其配置。
///
/// 服务器名称与主机地址是公共信息；SSH、宝塔面板与 1Panel 各自拥有独立的
/// 端口、协议和认证凭据，可任意启用其中 1～3 种。
class ServerConnectionConfig {
  const ServerConnectionConfig({
    required this.name,
    required this.host,
    required this.sshEnabled,
    this.sshPort = 22,
    this.sshUsername = 'root',
    this.sshAuthType = SshAuthType.password,
    this.sshHostKey = '',
    this.sshCredentials,
    required this.onePanelEnabled,
    this.onePanelPort = 10000,
    this.onePanelIsHttps = false,
    this.onePanelAllowInsecureConnections = false,
    this.onePanelApiKey = '',
    this.onePanelProbe,
    this.onePanelEditionOverride = PanelEditionOverride.auto,
    required this.baotaEnabled,
    this.baotaPort = 8888,
    this.baotaIsHttps = false,
    this.baotaAllowInsecureConnections = false,
    this.baotaApiKey = '',
    this.baotaProbe,
    this.baotaEditionOverride = PanelEditionOverride.auto,
  });

  final String name;
  final String host;

  final bool sshEnabled;
  final int sshPort;
  final String sshUsername;
  final SshAuthType sshAuthType;
  final String sshHostKey;
  final SshCredentials? sshCredentials;

  final bool onePanelEnabled;
  final int onePanelPort;
  final bool onePanelIsHttps;
  final bool onePanelAllowInsecureConnections;
  final String onePanelApiKey;
  final PanelProbeResult? onePanelProbe;
  final PanelEditionOverride onePanelEditionOverride;

  final bool baotaEnabled;
  final int baotaPort;
  final bool baotaIsHttps;
  final bool baotaAllowInsecureConnections;
  final String baotaApiKey;
  final PanelProbeResult? baotaProbe;
  final PanelEditionOverride baotaEditionOverride;

  bool get hasAnyEnabled => sshEnabled || onePanelEnabled || baotaEnabled;
}
