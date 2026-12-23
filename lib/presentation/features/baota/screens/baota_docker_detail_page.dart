import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_docker_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';
import 'baota_docker_logs_page.dart';

/// 容器详情与实时状态。
///
/// CPU / 内存使用率在面板中通过 WebSocket 推送（`get_all_stats`），
/// 普通 HTTP 接口拿不到；这里展示 inspect 得到的实时状态并自动刷新，
/// 并在页面上明确说明该限制。
class BaotaDockerDetailPage extends ConsumerStatefulWidget {
  const BaotaDockerDetailPage({
    super.key,
    required this.serverId,
    required this.container,
    this.refreshInterval = const Duration(seconds: 5),
  });

  final int serverId;
  final BaotaDockerContainer container;

  /// 自动刷新间隔；测试可缩短以验证轮询不会重叠。
  final Duration refreshInterval;

  @override
  ConsumerState<BaotaDockerDetailPage> createState() =>
      _BaotaDockerDetailPageState();
}

class _BaotaDockerDetailPageState extends ConsumerState<BaotaDockerDetailPage> {
  Timer? _timer;
  BaotaDockerContainerConfig? _config;
  bool _loading = true;
  bool _busy = false;
  bool _refreshing = false;
  Object? _error;

  String get _key =>
      widget.container.id.isNotEmpty ? widget.container.id : widget.container.name;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(widget.refreshInterval, (_) {
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final config = await BaotaDockerApi(client).getContainerConfig(_key);
      if (!mounted) return;
      setState(() {
        _config = config;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = error;
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _operate(String operation) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaDockerApi(client).operate(widget.container, operation);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      await _load(silent: true);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.containers_deleteContainer,
      content: l10n.baota_dockerDeleteContainerConfirm(widget.container.name),
      icon: TablerIcons.trash,
      destructive: true,
      confirmText: l10n.common_delete,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaDockerApi(client).deleteContainer(widget.container);
      if (!mounted) return;
      showAppSuccessToast(l10n.containers_deleteSuccess);
      ref.invalidate(baotaDockerContainersProvider(widget.serverId));
      _timer?.cancel();
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        l10n.containers_deleteFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openLogs() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaDockerLogsPage(
          serverId: widget.serverId,
          container: widget.container,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_loading) {
      return FrostedScaffold(
        title: l10n.baota_containerDetail,
        body: Padding(
          padding: EdgeInsets.fromLTRB(
            0,
            FrostedScaffold.contentTopPadding(context) + 10,
            0,
            32,
          ),
          child: const BaotaLoadingView(itemCount: 3, itemHeight: 110),
        ),
      );
    }
    if (_error != null && _config == null) {
      return FrostedScaffold(
        title: l10n.baota_containerDetail,
        body: BaotaErrorView(error: _error!, onRetry: _load),
      );
    }

    final config = _config;
    final container = widget.container;
    final running = container.isRunning;
    final showRunning = config != null && config.state.isNotEmpty
        ? _runningFromState(config.state)
        : running;
    final uptime = config?.uptimeLabel ?? '';
    final statusColor = showRunning == true
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : showRunning == false
        ? AppColors.secondaryLabel(context)
        : AppColors.tertiaryLabel(context);

    return FrostedScaffold(
      title: l10n.baota_containerDetail,
      trailingBuilder: (isDark, isOverlapping) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: () => _load(),
            child: const Icon(TablerIcons.refresh, size: 20),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _busy ? null : _delete,
            child: Icon(
              TablerIcons.trash,
              size: 19,
              color: CupertinoColors.systemRed.resolveFrom(context),
            ),
          ),
        ],
      ),
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 6,
          16,
          36,
        ),
        children: [
          PanelListCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        TablerIcons.brand_docker,
                        size: 24,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            container.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.label(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            container.image,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.secondaryLabel(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: showRunning == true
                          ? l10n.baota_statusRunning
                          : showRunning == false
                          ? l10n.baota_statusStopped
                          : l10n.common_unknown,
                      active: showRunning,
                      activeColor: statusColor,
                      inactiveColor: statusColor,
                    ),
                  ],
                ),
                if (uptime.isNotEmpty || (config?.restartCount ?? 0) > 0) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      if (uptime.isNotEmpty)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              TablerIcons.clock_play,
                              size: 14,
                              color: AppColors.tertiaryLabel(context),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${l10n.baota_containerUptime}  $uptime',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.secondaryLabel(context),
                              ),
                            ),
                          ],
                        ),
                      if ((config?.restartCount ?? 0) > 0)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              TablerIcons.rotate_clockwise,
                              size: 14,
                              color: AppColors.tertiaryLabel(context),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${l10n.baota_containerRestarts}  ${config!.restartCount}',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.secondaryLabel(context),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _HeroAction(
                        icon: TablerIcons.file_text,
                        label: l10n.baota_containerLogs,
                        color: CupertinoColors.systemOrange.resolveFrom(
                          context,
                        ),
                        onTap: _openLogs,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _HeroAction(
                        icon: showRunning == true
                            ? TablerIcons.player_stop
                            : TablerIcons.player_play,
                        label: showRunning == false
                            ? l10n.containers_start
                            : l10n.containers_stop,
                        color: showRunning == true
                            ? CupertinoColors.systemRed.resolveFrom(context)
                            : CupertinoColors.systemGreen.resolveFrom(context),
                        onTap: _busy || showRunning == null
                            ? null
                            : () =>
                                  _operate(showRunning ? 'stop' : 'start'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _HeroAction(
                        icon: TablerIcons.refresh,
                        label: l10n.containers_restart,
                        color: CupertinoColors.activeBlue.resolveFrom(context),
                        onTap: _busy ? null : () => _operate('restart'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  TablerIcons.info_circle,
                  size: 13,
                  color: AppColors.tertiaryLabel(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.baota_containerLiveNote,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.45,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (config != null) ...[
            const SizedBox(height: 14),
            _Section(
              title: l10n.baota_containerBasic,
              children: [
                if (config.id.isNotEmpty)
                  _IdRow(id: config.id, label: l10n.baota_containerId),
                if (config.ipAddress.isNotEmpty)
                  _InfoRow(
                    label: l10n.baota_containerIp,
                    value: config.ipAddress,
                  ),
                if (config.network.isNotEmpty)
                  _InfoRow(
                    label: l10n.baota_containerNetwork,
                    value: config.network,
                  ),
                if (config.ports.isNotEmpty)
                  _InfoRow(
                    label: l10n.baota_containerPorts,
                    value: config.ports.entries
                        .map((entry) => '${entry.value} → ${entry.key}')
                        .join('\n'),
                    multiline: true,
                  ),
                _InfoRow(
                  label: l10n.baota_containerRestartPolicy,
                  value: config.restartPolicy.isEmpty
                      ? '—'
                      : config.restartPolicy,
                ),
                _InfoRow(
                  label: l10n.baota_containerStartedAt,
                  value: _formatTime(config.startedAt),
                ),
                _InfoRow(
                  label: l10n.baota_containerCreatedAt,
                  value: _formatTime(config.createdAt),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _Section(
              title: l10n.baota_containerResources,
              children: [
                _InfoRow(
                  label: l10n.baota_containerCpuLimit,
                  value: config.cpuQuota <= 0
                      ? l10n.baota_containerNoLimit
                      : '${config.cpuQuota.toStringAsFixed(2)} CPU',
                ),
                _InfoRow(
                  label: l10n.baota_containerMemoryLimit,
                  value: config.memoryLimit.isEmpty
                      ? l10n.baota_containerNoLimit
                      : config.memoryLimit,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _Section(
              title: l10n.baota_containerConfig,
              children: [
                if (config.command.isNotEmpty)
                  _InfoRow(
                    label: l10n.baota_containerCommand,
                    value: config.command,
                    multiline: true,
                    mono: true,
                  ),
                if (config.volumes.isNotEmpty)
                  _InfoRow(
                    label: l10n.baota_containerMounts,
                    value: config.volumes,
                    multiline: true,
                    mono: true,
                  ),
                if (config.environment.isNotEmpty)
                  _InfoRow(
                    label: l10n.baota_containerEnv,
                    value: config.environment,
                    multiline: true,
                    mono: true,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// 过渡态（paused/restarting）返回 null，避免误显示为“已停止”。
  static bool? _runningFromState(String state) {
    final value = state.trim().toLowerCase();
    if (value == 'running') return true;
    if (const {
      'paused',
      'restarting',
      'removing',
      'created',
    }.contains(value)) {
      return null;
    }
    if (const {'exited', 'dead', 'stopped', 'stop'}.contains(value)) {
      return false;
    }
    return null;
  }

  static String _formatTime(String value) {
    final time = DateTime.tryParse(value);
    if (time == null || time.year <= 1) return '—';
    final local = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

class _HeroAction extends StatelessWidget {
  const _HeroAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effective = onTap == null ? AppColors.tertiaryLabel(context) : color;
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(vertical: 9),
      minimumSize: Size.zero,
      color: effective.withValues(alpha: 0.1),
      disabledColor: CupertinoColors.systemGrey.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(10),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 14, color: effective),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: effective,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IdRow extends StatelessWidget {
  const _IdRow({required this.id, required this.label});

  final String id;
  final String label;

  @override
  Widget build(BuildContext context) {
    final short = id.length > 16 ? id.substring(0, 16) : id;
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: id));
        if (!context.mounted) return;
        showAppSuccessToast(context.l10n.common_copiedToClipboard);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 96,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                short,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: AppColors.label(context),
                ),
              ),
            ),
            Icon(
              TablerIcons.copy,
              size: 14,
              color: AppColors.tertiaryLabel(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ),
        PanelListCard(
          padding: const EdgeInsets.symmetric(vertical: 2),
          margin: EdgeInsets.zero,
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.multiline = false,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool multiline;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: multiline
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: multiline ? 76 : 96,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              textAlign: multiline ? TextAlign.left : TextAlign.right,
              style: TextStyle(
                height: multiline ? 1.5 : 1.2,
                fontFamily: mono ? 'monospace' : null,
                fontSize: multiline ? 11.5 : 12.5,
                fontWeight: FontWeight.w500,
                color: AppColors.label(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
