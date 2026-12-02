/// 面板版本/授权档位。
///
/// 1Panel 只有社区版/专业版；宝塔面板常见的是基础版/专业版/企业版。这里用
/// 同一套模型表达，UI 只负责把档位翻译成对应产品的文案。
enum PanelEdition {
  unknown('unknown'),
  community('community'),
  basic('basic'),
  pro('pro'),
  enterprise('enterprise');

  const PanelEdition(this.storageName);

  final String storageName;

  /// 专业版及以上（企业版包含专业版能力）。
  bool get isPro => this == PanelEdition.pro || this == PanelEdition.enterprise;

  bool get isEnterprise => this == PanelEdition.enterprise;

  static PanelEdition fromName(String? name) {
    return values.firstWhere(
      (edition) => edition.storageName == name,
      orElse: () => PanelEdition.unknown,
    );
  }
}

/// 一次面板探测的版本信息。
class PanelVersionInfo {
  const PanelVersionInfo({
    required this.productName,
    required this.version,
    required this.edition,
    this.note = '',
    this.checkedAt,
  });

  /// 面板产品名，例如 `1Panel`、`宝塔面板`。
  final String productName;

  /// 面板版本号，例如 `13.2.0`。未知时为空字符串。
  final String version;

  final PanelEdition edition;

  /// 探测说明，例如「安全扫描接口可用」或失败原因。不包含密钥。
  final String note;

  final DateTime? checkedAt;

  static const unknown = PanelVersionInfo(
    productName: '',
    version: '',
    edition: PanelEdition.unknown,
  );
}
