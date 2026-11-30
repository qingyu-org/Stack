/// 面板类型。
///
/// 已实现 1Panel、宝塔面板与「纯服务器（SSH）」三种连接方式。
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
