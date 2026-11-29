import '../../core/network/baota_client.dart';
import '../../domain/entities/panel_node.dart';
import '../../domain/entities/panel_probe_result.dart';
import '../api/baota/baota_system_api.dart';

/// 宝塔面板连接探测。
///
/// 只调用只读的系统状态接口验证签名和白名单；失败时把错误向上抛出，
/// 让添加面板流程显示可理解的鉴权 / 网络 / 版本错误。
class BaotaProbeService {
  const BaotaProbeService._();

  static Future<PanelProbeResult> detect(BaotaClient client) async {
    final overview = await BaotaSystemApi(client).getOverview();
    return PanelProbeResult(
      isPro: false,
      nodes: [PanelNode.local(version: overview.system)],
      nodeApiAvailable: false,
    );
  }
}
