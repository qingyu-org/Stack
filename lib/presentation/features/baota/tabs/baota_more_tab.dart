import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/in_app_browser_page.dart';
import '../screens/baota_backups_page.dart';
import '../screens/baota_environment_page.dart';
import '../screens/baota_deploy_page.dart';
import '../screens/baota_firewall_page.dart';
import '../screens/baota_java_page.dart';
import '../screens/baota_ftp_page.dart';
import '../screens/baota_monitor_page.dart';
import '../screens/baota_ssh_page.dart';
import '../screens/baota_tasks_page.dart';
import '../tabs/baota_cron_tab.dart';
import '../tabs/baota_databases_tab.dart';
import '../../servers/providers/servers_provider.dart';
import '../providers/baota_plugin_provider.dart';
import '../providers/baota_providers.dart';
import '../screens/baota_plugin_center_page.dart';
import '../screens/baota_https_settings_page.dart';
import '../screens/baota_tools_page.dart';

/// 宝塔“更多”页：把数据库、计划任务和工具箱从主底栏移到二级入口，
/// 让主导航与 1Panel 的“概览、网站、文件、容器、更多”保持一致。
class BaotaMoreTab extends ConsumerWidget {
  const BaotaMoreTab({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // 预取五个插件的安装状态：切到“更多”时就开始加载，打开插件中心时
    // 不再出现从空白骨架到内容的闪烁。
    final pluginsAsync = ref.watch(baotaPluginCatalogProvider(serverId));
    final wafInstalled = pluginsAsync.valueOrNull?.entries.any(
      (entry) => entry.spec.id == 'btwaf' && entry.info?.installed == true,
    );
    if (wafInstalled == true) {
      // 已安装 WAF 时预取概览，打开页面即可看到数据而不是先闪骨架。
      ref.watch(baotaWafProvider(serverId));
    }
    Uri? panelUrl;
    final servers = ref.watch(serversNotifierProvider).valueOrNull;
    if (servers != null) {
      for (final server in servers) {
        if (server.id == serverId) {
          panelUrl = server.baseUrl;
          break;
        }
      }
    }
    final pluginSubtitle = pluginsAsync.when(
      data: (catalog) =>
          '${catalog.installedCount}/${catalog.entries.length} · '
          '${l10n.baota_morePluginsSubtitle}',
      loading: () => l10n.common_loading,
      error: (_, _) => l10n.baota_pluginCheckFailed,
    );
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _MoreGroupLabel(text: l10n.baota_moreResourceGroup),
        _MoreTile(
          icon: TablerIcons.database,
          color: CupertinoColors.systemTeal,
          title: l10n.baota_tabDatabases,
          subtitle: l10n.baota_moreDatabasesSubtitle,
          onTap: () => _openFeature(
            context,
            title: l10n.baota_tabDatabases,
            child: BaotaDatabasesTab(serverId: serverId),
          ),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.clock,
          color: CupertinoColors.systemOrange,
          title: l10n.baota_tabCron,
          subtitle: l10n.baota_moreCronSubtitle,
          onTap: () => _openFeature(
            context,
            title: l10n.baota_tabCron,
            child: BaotaCronTab(serverId: serverId),
          ),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.rocket,
          color: CupertinoColors.systemPurple,
          title: l10n.baota_deployTitle,
          subtitle: l10n.baota_deploySubtitle,
          onTap: () => _push(context, BaotaDeployPage(serverId: serverId)),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.coffee,
          color: CupertinoColors.systemOrange,
          title: l10n.baota_javaTitle,
          subtitle: l10n.baota_javaSubtitle,
          onTap: () => _push(context, BaotaJavaPage(serverId: serverId)),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.folder,
          color: CupertinoColors.systemYellow,
          title: l10n.baota_ftpTitle,
          subtitle: l10n.baota_ftpSubtitle,
          onTap: () => _push(context, BaotaFtpPage(serverId: serverId)),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.database_export,
          color: CupertinoColors.systemPurple,
          title: l10n.baota_backupTitle,
          subtitle: l10n.baota_backupMoreSubtitle,
          onTap: () =>
              _push(context, BaotaBackupsPage(serverId: serverId)),
        ),
        const SizedBox(height: 20),
        _MoreGroupLabel(text: l10n.baota_moreSecurityGroup),
        _MoreTile(
          icon: TablerIcons.shield_check,
          color: CupertinoColors.systemGreen,
          title: l10n.baota_firewallTitle,
          subtitle: l10n.baota_moreFirewallSubtitle,
          onTap: () => _push(context, BaotaFirewallPage(serverId: serverId)),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.terminal_2,
          color: CupertinoColors.systemBlue,
          title: l10n.baota_sshTitle,
          subtitle: l10n.baota_moreSshSubtitle,
          onTap: () => _push(context, BaotaSshPage(serverId: serverId)),
        ),
        const SizedBox(height: 20),
        _MoreGroupLabel(text: l10n.baota_morePluginsGroup),
        _MoreTile(
          icon: TablerIcons.plug_connected,
          color: CupertinoColors.systemIndigo,
          title: l10n.baota_pluginCenterTitle,
          subtitle: pluginSubtitle,
          onTap: () =>
              _push(context, BaotaPluginCenterPage(serverId: serverId)),
        ),
        const SizedBox(height: 20),
        _MoreGroupLabel(text: l10n.baota_moreSystemGroup),
        _MoreTile(
          icon: TablerIcons.packages,
          color: CupertinoColors.systemTeal,
          title: l10n.baota_envTitle,
          subtitle: l10n.baota_moreEnvSubtitle,
          onTap: () => _push(context, BaotaEnvironmentPage(serverId: serverId)),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.gauge,
          color: CupertinoColors.systemPurple,
          title: l10n.baota_monitorTitle,
          subtitle: l10n.baota_moreMonitorSubtitle,
          onTap: () => _push(context, BaotaMonitorPage(serverId: serverId)),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.list_check,
          color: CupertinoColors.systemTeal,
          title: l10n.baota_tasksTitle,
          subtitle: l10n.baota_tasksSubtitle,
          onTap: () => _push(context, BaotaTasksPage(serverId: serverId)),
        ),
        const SizedBox(height: 20),
        _MoreGroupLabel(text: l10n.baota_moreToolsGroup),
        _MoreTile(
          icon: TablerIcons.tool,
          color: CupertinoColors.systemGreen,
          title: l10n.baota_moreTools,
          subtitle: l10n.baota_moreToolsSubtitle,
          onTap: () => _push(context, BaotaToolsPage(serverId: serverId)),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.shield_lock,
          color: CupertinoColors.systemIndigo,
          title: l10n.baota_httpsTitle,
          subtitle: l10n.baota_httpsSubtitle,
          onTap: () => _push(
            context,
            BaotaHttpsSettingsPage(serverId: serverId),
          ),
        ),
        if (panelUrl != null) ...[
          const SizedBox(height: 8),
          _MoreTile(
            icon: TablerIcons.terminal_2,
            color: CupertinoColors.systemOrange,
            title: l10n.baota_webTerminal,
            subtitle: l10n.baota_webTerminalSubtitle,
            onTap: () => _push(
              context,
              InAppBrowserPage(
                title: l10n.baota_webTerminal,
                initialUrl: panelUrl!.replace(path: '/xterm'),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _MoreGroupLabel(text: l10n.baota_webPanelGroup),
          _MoreTile(
            icon: TablerIcons.browser,
            color: CupertinoColors.systemBlue,
            title: l10n.baota_webPanel,
            subtitle: l10n.baota_webPanelSubtitle,
            onTap: () => _push(
              context,
              InAppBrowserPage(
                title: l10n.baota_webPanel,
                initialUrl: panelUrl!,
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => page));
  }

  void _openFeature(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => _BaotaFeaturePage(title: title, child: child),
      ),
    );
  }
}

class _BaotaFeaturePage extends StatelessWidget {
  const _BaotaFeaturePage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FrostedScaffold(
      title: title,
      body: Padding(
        padding: EdgeInsets.only(
          top: FrostedScaffold.contentTopPadding(context) + 4,
        ),
        child: child,
      ),
    );
  }
}

class _MoreGroupLabel extends StatelessWidget {
  const _MoreGroupLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.tertiaryLabel(context),
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.5,
        ),
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
        borderRadius: BorderRadius.circular(14),
        onPressed: onTap,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              CupertinoIcons.chevron_right,
              size: 16,
              color: AppColors.tertiaryLabel(context),
            ),
          ],
        ),
      ),
    );
  }
}
