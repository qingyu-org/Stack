import '../entities/panel_probe_result.dart';
import '../entities/panel_type.dart';
import '../entities/server.dart';
import '../entities/ssh_credentials.dart';

/// 面板服务器仓库抽象。
///
/// 封装服务器元数据 + API Key 的读写，屏蔽底层存储细节。
abstract class ServerRepository {
  Future<List<Server>> list();

  Future<Server?> find(int id);

  Future<String?> getApiKey(int id);

  Future<String?> getPanelApiKey(int id, PanelType panelType);

  Future<void> savePanelApiKey(int id, PanelType panelType, String apiKey);

  Future<void> deletePanelApiKey(int id, PanelType panelType);

  /// 新增一个面板（写入元数据 + 安全存储 API Key）。
  Future<Server> add({
    String? name,
    required String host,
    required int port,
    PanelType panelType = PanelType.onePanel,
    required bool isHttps,
    required bool allowInsecureConnections,
    required String apiKey,
    PanelProbeResult? probe,
  });

  /// 更新服务器元数据（可选更新 API Key）。
  Future<void> update(Server server, {String? apiKey});

  /// 新增一台纯 SSH 服务器（元数据 + 安全存储凭据）。
  Future<Server> addSsh({
    String? name,
    required String host,
    required int port,
    required String username,
    required SshAuthType authType,
    required SshCredentials credentials,
    String hostKey = '',
  });

  /// 新增一台可同时启用多种连接方式的服务器。
  ///
  /// [server] 已包含公共信息、各协议端点及探测元数据；凭据通过安全存储保存。
  Future<Server> addConfigured(
    Server server, {
    SshCredentials? sshCredentials,
    String onePanelApiKey = '',
    String baotaApiKey = '',
  });

  Future<SshCredentials?> getSshCredentials(int id);

  Future<void> saveSshCredentials(int id, SshCredentials credentials);

  Future<void> deleteSshCredentials(int id);

  Future<void> remove(int id);

  /// 按新顺序持久化排序索引。
  Future<void> reorder(List<int> orderedIds);
}
