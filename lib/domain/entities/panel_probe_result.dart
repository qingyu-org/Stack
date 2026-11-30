import '../../domain/entities/panel_edition.dart';
import '../../domain/entities/panel_node.dart';

/// 添加 / 编辑面板时自动探测出的版本与专业版信息。
class PanelProbeResult {
  const PanelProbeResult({
    required this.isPro,
    required this.nodes,
    this.licenseStatus = '',
    this.productPro = '',
    this.nodeApiAvailable = false,
    this.apiError = '',
    this.panelProductName = '',
    this.panelVersion = '',
    this.edition = PanelEdition.unknown,
    this.editionNote = '',
  });

  final bool isPro;

  /// 始终包含 `local`，并按主节点优先排序。
  final List<PanelNode> nodes;

  final String licenseStatus;
  final String productPro;

  /// `/core/nodes/*` 是否可用（可用即代表面板至少具备多机能力）。
  final bool nodeApiAvailable;

  /// 探测失败原因，仅用于调试/提示，不影响添加面板。
  final String apiError;

  /// 面板产品名，例如 `1Panel`、`宝塔面板`。
  final String panelProductName;

  /// 面板版本号，例如 `13.2.0`。
  final String panelVersion;

  final PanelEdition edition;

  /// 版本/授权探测说明，例如「安全扫描接口可用」。
  final String editionNote;
}
