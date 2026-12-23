import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_database_api.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';

/// 宝塔 MySQL 服务面板：MySQL 已安装时提供启动/停止/重启。
class BaotaMysqlServicePanel extends ConsumerStatefulWidget {
  const BaotaMysqlServicePanel({
    super.key,
    required this.serverId,
    this.onChanged,
  });

  final int serverId;

  /// 启停成功后回调，供当前页刷新自身数据。
  final VoidCallback? onChanged;

  @override
  ConsumerState<BaotaMysqlServicePanel> createState() =>
      _BaotaMysqlServicePanelState();
}

class _BaotaMysqlServicePanelState
    extends ConsumerState<BaotaMysqlServicePanel> {
  String? _action;

  Future<BaotaDatabaseApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaDatabaseApi(client);
  }

  Future<void> _operateMysql(String type) async {
    if (_action != null) return;
    final l10n = context.l10n;
    setState(() => _action = type);
    try {
      final api = await _api();
      await api.operateMysql(type);
      if (!mounted) return;
      ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
      ref.invalidate(baotaDatabasesProvider(widget.serverId));
      widget.onChanged?.call();
      showAppSuccessToast(switch (type) {
        'start' => l10n.baota_envStarted,
        'stop' => l10n.baota_envStopped,
        _ => l10n.baota_envRestarted,
      });
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _action = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref
        .watch(baotaDatabaseServiceProvider(widget.serverId))
        .valueOrNull;
    if (state == null || !state.installed) return const SizedBox.shrink();
    final version =
        ref
            .watch(
              baotaPluginProvider((serverId: widget.serverId, name: 'mysql')),
            )
            .valueOrNull
            ?.installedVersion ??
        '';
    return _MysqlServiceCard(
      running: state.running,
      version: version,
      busyAction: _action,
      onOperate: _operateMysql,
    );
  }
}

class _MysqlServiceCard extends StatelessWidget {
  const _MysqlServiceCard({
    required this.running,
    required this.version,
    required this.busyAction,
    required this.onOperate,
  });

  final bool running;
  final String version;
  final String? busyAction;
  final ValueChanged<String> onOperate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = busyAction != null;
    return PanelListCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: CupertinoColors.systemBlue
                      .resolveFrom(context)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  TablerIcons.database,
                  size: 19,
                  color: CupertinoColors.systemBlue.resolveFrom(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'MySQL',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    // 已安装时在服务卡片上显示面板回报的实际版本号。
                    if (version.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.tertiaryBackground(context),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          version,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              StatusPill(
                label: running
                    ? l10n.baota_statusRunning
                    : l10n.baota_statusStopped,
                active: running,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MysqlActionButton(
                  icon: TablerIcons.player_play,
                  label: l10n.baota_start,
                  color: CupertinoColors.systemGreen,
                  busy: busyAction == 'start',
                  onTap: busy || running ? null : () => onOperate('start'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MysqlActionButton(
                  icon: TablerIcons.player_stop,
                  label: l10n.baota_stop,
                  color: CupertinoColors.systemRed,
                  busy: busyAction == 'stop',
                  onTap: busy || !running ? null : () => onOperate('stop'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MysqlActionButton(
                  icon: TablerIcons.refresh,
                  label: l10n.baota_envRestart,
                  color: CupertinoColors.systemOrange,
                  busy: busyAction == 'restart',
                  onTap: busy ? null : () => onOperate('restart'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MysqlActionButton extends StatelessWidget {
  const _MysqlActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final resolved = CupertinoDynamicColor.resolve(color, context);
    final enabled = onTap != null;
    final effectiveColor = enabled
        ? resolved
        : AppColors.tertiaryLabel(context);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      minimumSize: Size.zero,
      color: effectiveColor.withValues(alpha: enabled ? 0.12 : 0.08),
      borderRadius: BorderRadius.circular(11),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            CupertinoActivityIndicator(radius: 7, color: effectiveColor)
          else
            Icon(icon, size: 15, color: effectiveColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: effectiveColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
