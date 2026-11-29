/// 面板类型。
///
/// 1Panel 与宝塔面板（Baota / aaPanel）分别使用两套 API 和签名方式；
/// 「纯服务器（SSH）」不经过面板。三种类型都已实现，保留名称以便兼容
/// 已保存的数据。
enum PanelType {
  onePanel('1panel', supported: true),
  bareMetal('baremetal', supported: true),
  baota('baota', supported: true);

  const PanelType(this.storageName, {required this.supported});

  final String storageName;

  /// 当前版本是否已经实现该类型的连接逻辑。
  final bool supported;

  static PanelType fromName(String? name) {
    return values.firstWhere(
      (type) => type.storageName == name,
      orElse: () => PanelType.onePanel,
    );
  }
}
