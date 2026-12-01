import '../entities/panel_type.dart';

/// 面板能力矩阵。
///
/// 页面只根据这里的结果决定「显示 / 隐藏 / 只读」，不直接判断面板类型，
/// 避免宝塔页面出现可点击但必然 404 的菜单。
class PanelCapabilities {
  const PanelCapabilities({
    required this.websiteList,
    required this.websiteCreate,
    required this.websiteCreateSsl,
    required this.websiteCreateFtp,
    required this.websiteCreateFtpCredentials,
    required this.websiteCreateDatabase,
    required this.websiteCreateIpv6,
    required this.websiteDelete,
    required this.websiteStartStop,
    required this.websiteDomains,
    required this.websiteSsl,
    required this.websiteLogs,
    required this.websiteConfig,
    required this.websiteGroups,
    required this.websiteAdvanced,
    required this.openResty,
    required this.phpRuntime,
    required this.appStore,
    required this.databases,
    required this.cronjobs,
    required this.firewall,
    required this.sslManage,
    required this.files,
    required this.containers,
    required this.proFeatures,
    required this.baotaTools,
  });

  final bool websiteList;
  final bool websiteCreate;

  /// 创建站点时是否可同时申请/绑定 SSL 证书。
  final bool websiteCreateSsl;

  /// 创建站点时是否可同时启用 FTP。
  final bool websiteCreateFtp;

  /// 创建站点时是否可自定义 FTP 账号密码；为 false 时由面板自动生成。
  final bool websiteCreateFtpCredentials;

  /// 创建站点时是否可同时创建数据库并自定义库名/账号密码。
  final bool websiteCreateDatabase;

  /// 创建站点时是否支持同时添加 IPv6 域名。
  final bool websiteCreateIpv6;

  final bool websiteDelete;
  final bool websiteStartStop;
  final bool websiteDomains;
  final bool websiteSsl;
  final bool websiteLogs;
  final bool websiteConfig;

  /// 1Panel 的网站分组；宝塔分类由站点接口提供，暂未接入。
  final bool websiteGroups;

  /// 反代、重写、防盗链、CORS、真实 IP、限流、默认文档等 1Panel 专属配置。
  final bool websiteAdvanced;

  final bool openResty;
  final bool phpRuntime;
  final bool appStore;
  final bool databases;
  final bool cronjobs;
  final bool firewall;
  final bool sslManage;
  final bool files;
  final bool containers;
  final bool proFeatures;

  /// 宝塔专属工具箱（服务管理、安全扫描、插件列表）。
  final bool baotaTools;

  static const onePanel = PanelCapabilities(
    websiteList: true,
    websiteCreate: true,
    websiteCreateSsl: true,
    websiteCreateFtp: true,
    websiteCreateFtpCredentials: true,
    websiteCreateDatabase: true,
    websiteCreateIpv6: true,
    websiteDelete: true,
    websiteStartStop: true,
    websiteDomains: true,
    websiteSsl: true,
    websiteLogs: true,
    websiteConfig: true,
    websiteGroups: true,
    websiteAdvanced: true,
    openResty: true,
    phpRuntime: true,
    appStore: true,
    databases: true,
    cronjobs: true,
    firewall: true,
    sslManage: true,
    files: true,
    containers: true,
    proFeatures: true,
    baotaTools: false,
  );

  /// 宝塔面板当前已接入的能力。
  ///
  /// 只读/写入边界与设计文档一致：先保证列表、创建、启停、域名、SSL 查询、
  /// 日志和配置读取；软件商店、数据库、计划任务等入口在后续增量接入前
  /// 不作为可点击页面展示。
  static const baota = PanelCapabilities(
    websiteList: true,
    websiteCreate: true,
    // 宝塔 AddSite 只接受 ftp/sql 布尔开关，且 sql=true 在数据库服务
    // 缺失时直接返回 404；SSL、IPv6 与自定义账号均不在该接口参数内。
    websiteCreateSsl: false,
    websiteCreateFtp: true,
    websiteCreateFtpCredentials: false,
    websiteCreateDatabase: false,
    websiteCreateIpv6: false,
    websiteDelete: true,
    websiteStartStop: true,
    websiteDomains: true,
    websiteSsl: true,
    websiteLogs: true,
    websiteConfig: false,
    websiteGroups: false,
    websiteAdvanced: false,
    openResty: false,
    phpRuntime: false,
    appStore: false,
    databases: false,
    cronjobs: false,
    firewall: false,
    sslManage: false,
    files: false,
    containers: false,
    proFeatures: false,
    baotaTools: true,
  );

  static const bareMetal = PanelCapabilities(
    websiteList: false,
    websiteCreate: false,
    websiteCreateSsl: false,
    websiteCreateFtp: false,
    websiteCreateFtpCredentials: false,
    websiteCreateDatabase: false,
    websiteCreateIpv6: false,
    websiteDelete: false,
    websiteStartStop: false,
    websiteDomains: false,
    websiteSsl: false,
    websiteLogs: false,
    websiteConfig: false,
    websiteGroups: false,
    websiteAdvanced: false,
    openResty: false,
    phpRuntime: false,
    appStore: false,
    databases: false,
    cronjobs: false,
    firewall: false,
    sslManage: false,
    files: true,
    containers: false,
    proFeatures: false,
    baotaTools: false,
  );

  static PanelCapabilities forPanel(PanelType type) {
    return switch (type) {
      PanelType.onePanel => onePanel,
      PanelType.baota => baota,
      PanelType.bareMetal => bareMetal,
    };
  }
}
