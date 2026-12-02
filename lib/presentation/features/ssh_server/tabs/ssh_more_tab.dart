import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../screens/ssh_cron_page.dart';
import '../screens/ssh_keys_page.dart';
import '../tabs/ssh_processes_tab.dart';
import '../tabs/ssh_terminal_tab.dart';
import '../widgets/ssh_tools_sheets.dart';

/// SSH 详情页的“更多”标签。
///
/// 主导航保持与 1Panel / 宝塔一致的“概览、文件、容器、更多”，终端、进程、
/// 计划任务、SSH 密钥和运维工具收进这里。
class SshMoreTab extends StatelessWidget {
  const SshMoreTab({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
      children: [
        _MoreGroupLabel(text: l10n.ssh_more_hostGroup),
        _MoreTile(
          icon: TablerIcons.terminal_2,
          color: CupertinoColors.systemTeal,
          title: l10n.ssh_tabTerminal,
          subtitle: l10n.ssh_more_terminalSubtitle,
          onTap: () => _openFeature(
            context,
            title: l10n.ssh_tabTerminal,
            child: SshTerminalTab(serverId: serverId, isActive: true),
          ),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.cpu,
          color: CupertinoColors.systemBlue,
          title: l10n.ssh_tabProcesses,
          subtitle: l10n.ssh_more_processesSubtitle,
          onTap: () => _openFeature(
            context,
            title: l10n.ssh_tabProcesses,
            child: SshProcessesTab(serverId: serverId, isActive: true),
          ),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.clock,
          color: CupertinoColors.systemOrange,
          title: l10n.ssh_cron_title,
          subtitle: l10n.ssh_more_cronSubtitle,
          onTap: () => Navigator.of(context).push(
            CupertinoPageRoute<void>(
              builder: (_) => SshCronPage(serverId: serverId),
            ),
          ),
        ),
        const SizedBox(height: 8),
        _MoreTile(
          icon: TablerIcons.key,
          color: CupertinoColors.systemPurple,
          title: l10n.ssh_keys_title,
          subtitle: l10n.ssh_more_keysSubtitle,
          onTap: () => Navigator.of(context).push(
            CupertinoPageRoute<void>(
              builder: (_) => SshKeysPage(serverId: serverId),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _MoreGroupLabel(text: l10n.ssh_more_toolsGroup),
        _MoreTile(
          icon: TablerIcons.tool,
          color: CupertinoColors.systemGreen,
          title: l10n.ssh_tools_title,
          subtitle: l10n.ssh_more_toolsSubtitle,
          onTap: () => showSshToolsSheet(context, serverId: serverId),
        ),
      ],
    );
  }

  void _openFeature(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => _SshFeaturePage(title: title, child: child),
      ),
    );
  }
}

class _SshFeaturePage extends StatelessWidget {
  const _SshFeaturePage({required this.title, required this.child});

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
