import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_database_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_notice_sheet.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_mysql_service_panel.dart';
import '../widgets/baota_state_views.dart';
import 'baota_tasks_page.dart';

/// MySQL 运行状态、内存配置、日志与二进制日志清理。
class BaotaDatabaseStatusPage extends ConsumerStatefulWidget {
  const BaotaDatabaseStatusPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaDatabaseStatusPage> createState() =>
      _BaotaDatabaseStatusPageState();
}

class _BaotaDatabaseStatusPageState
    extends ConsumerState<BaotaDatabaseStatusPage> {
  Map<String, String> _runStatus = const {};
  Map<String, String> _config = const {};
  Map<String, String> _mysqlInfo = const {};
  BaotaBinlogStatus _binlog = const BaotaBinlogStatus();
  List<BaotaBinlogFile> _binlogFiles = const [];
  String _errorLogPath = '';
  bool _loading = true;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final BaotaClient client;
    try {
      client = await ref.read(baotaClientProvider(widget.serverId).future);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
      return;
    }
    final api = BaotaDatabaseApi(client);
    Object? firstError;
    Future<Map<String, String>> safeMap(
      Future<Map<String, String>> Function() load,
    ) async {
      try {
        return await load();
      } catch (error) {
        firstError ??= error;
        return const {};
      }
    }

    Future<String> safeText(Future<String> Function() load) async {
      try {
        return await load();
      } catch (error) {
        firstError ??= error;
        return '';
      }
    }

    Future<BaotaBinlogStatus> safeBinlog() async {
      try {
        return await api.getBinlogStatus();
      } catch (error) {
        firstError ??= error;
        return const BaotaBinlogStatus();
      }
    }

    Future<List<BaotaBinlogFile>> safeBinlogFiles() async {
      try {
        return await api.getBinlogFiles();
      } catch (_) {
        return const [];
      }
    }

    final results = await Future.wait<Object>([
      safeMap(api.getRunStatus),
      safeMap(api.getConfigStatus),
      safeText(api.getErrorLogPath),
      safeMap(api.getMysqlInfo),
      safeBinlog(),
      safeBinlogFiles(),
    ]);
    final runStatus = results[0] as Map<String, String>;
    final config = results[1] as Map<String, String>;
    final errorLogPath = results[2] as String;
    final mysqlInfo = results[3] as Map<String, String>;
    final binlog = results[4] as BaotaBinlogStatus;
    final binlogFiles = results[5] as List<BaotaBinlogFile>;
    if (!mounted) return;
    setState(() {
      _runStatus = runStatus;
      _config = config;
      _mysqlInfo = mysqlInfo;
      _binlog = binlog;
      _binlogFiles = binlogFiles;
      _errorLogPath = errorLogPath;
      _loading = false;
      _error = runStatus.isEmpty && config.isEmpty ? firstError : null;
    });
  }

  Future<void> _openLog(String title, Future<String> Function() loader) async {
    try {
      final text = await loader();
      if (!mounted) return;
      Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => _BaotaLogViewerPage(title: title, text: text),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
    }
  }

  Future<void> _showBinlogFiles() async {
    final l10n = context.l10n;
    final lines = [
      for (final file in _binlogFiles)
        '${file.name}  ${_formatBytes('${file.sizeBytes}')}'
            '${file.current ? '  (${l10n.baota_databaseBinlogCurrent})' : ''}',
    ];
    await showActionSheet<void>(
      context: context,
      builder: (_) => AppNoticeSheet(
        title: l10n.baota_databaseBinlogFilesTitle,
        content: lines.join('\n'),
        icon: TablerIcons.file_text,
      ),
    );
  }

  /// MySQL 安装中时，从服务卡片直接跳到面板后台任务队列。
  void _openTasks() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaTasksPage(serverId: widget.serverId),
      ),
    );
  }

  Future<void> _clearBinlog() async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: '7');
    try {
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_databaseClearBinlog,
          subtitle: l10n.baota_databaseClearBinlogHint,
          icon: TablerIcons.trash,
          fields: [
            PanelFormField(
              controller: controller,
              label: l10n.baota_databaseBinlogDays,
              placeholder: '7',
              keyboardType: TextInputType.number,
              autofocus: true,
            ),
          ],
          submitLabel: l10n.common_confirm,
          onSubmit: () async {
            final days = int.tryParse(controller.text.trim());
            if (days == null || days <= 0) {
              showAppErrorToast(l10n.baota_databaseBinlogDays);
              return false;
            }
            final confirmed = await showAppConfirmSheet(
              context,
              title: l10n.baota_databaseClearBinlog,
              content: l10n.baota_databaseClearBinlogConfirm('$days'),
              icon: TablerIcons.trash,
              confirmText: l10n.common_confirm,
              destructive: true,
            );
            if (!confirmed) return false;
            setState(() => _busy = true);
            try {
              final client = await ref.read(
                baotaClientProvider(widget.serverId).future,
              );
              await BaotaDatabaseApi(client).clearBinlog(days);
              if (!mounted) return false;
              showAppSuccessToast(l10n.baota_operationSucceeded);
              return true;
            } catch (error) {
              if (!mounted) return false;
              showAppErrorToast(
                l10n.baota_operationFailed,
                description: '$error',
              );
              return false;
            } finally {
              if (mounted) setState(() => _busy = false);
            }
          },
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final serviceState = ref
        .watch(baotaDatabaseServiceProvider(widget.serverId))
        .valueOrNull;
    if (_loading) {
      return FrostedScaffold(
        title: l10n.baota_databaseStatus,
        body: const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: PanelListSkeleton(itemCount: 4, itemHeight: 100),
        ),
      );
    }
    if (_error != null) {
      return FrostedScaffold(
        title: l10n.baota_databaseStatus,
        body: Column(
          children: [
            if (serviceState != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  FrostedScaffold.contentTopPadding(context) + 6,
                  16,
                  0,
                ),
                child: BaotaMysqlServicePanel(
                  serverId: widget.serverId,
                  onChanged: _load,
                  onOpenTasks: _openTasks,
                ),
              ),
            Expanded(
              child: BaotaErrorView(error: _error!, onRetry: _load),
            ),
          ],
        ),
      );
    }
    final metricRows = [
      if (_runStatus['Uptime'] != null)
        (l10n.baota_databaseUptime, _formatDuration(_runStatus['Uptime']!)),
      if (_runStatus['Threads_connected'] != null)
        (l10n.baota_databaseThreads, _runStatus['Threads_connected']!),
      if (_runStatus['Connections'] != null)
        (l10n.baota_databaseConnections, _runStatus['Connections']!),
      if (_runStatus['Slow_queries'] != null)
        (l10n.baota_databaseSlowQueries, _runStatus['Slow_queries']!),
      if (_runStatus['Bytes_received'] != null ||
          _runStatus['Bytes_sent'] != null)
        (
          l10n.baota_databaseTraffic,
          '↓ ${_formatBytes(_runStatus['Bytes_received'])}  '
              '↑ ${_formatBytes(_runStatus['Bytes_sent'])}',
        ),
    ];
    final configRows = _config.entries.take(16).toList(growable: false);
    return FrostedScaffold(
      title: l10n.baota_databaseStatus,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: _busy ? null : _load,
        child: const Icon(TablerIcons.refresh, size: 20),
      ),
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 6,
          16,
          32,
        ),
        children: [
          if (serviceState != null) ...[
            BaotaMysqlServicePanel(
              serverId: widget.serverId,
              onChanged: _load,
              onOpenTasks: _openTasks,
            ),
            const SizedBox(height: 12),
          ],
          _Section(
            title: l10n.baota_databaseKeyMetrics,
            children: [
              if (metricRows.isEmpty)
                _EmptyLine(text: l10n.baota_loadFailed)
              else
                for (final row in metricRows)
                  _InfoRow(label: row.$1, value: row.$2),
            ],
          ),
          if (_mysqlInfo.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Section(
              title: l10n.baota_databaseMysqlInfo,
              children: [
                if (_mysqlInfo['datadir'] != null)
                  _InfoRow(
                    label: l10n.baota_databaseDataDir,
                    value: _mysqlInfo['datadir']!,
                  ),
                if (_mysqlInfo['port'] != null)
                  _InfoRow(
                    label: l10n.baota_databasePort,
                    value: _mysqlInfo['port']!,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _Section(
            title: l10n.baota_databaseBinlog,
            children: [
              _InfoRow(
                label: l10n.baota_databaseBinlogStatus,
                value: _binlog.enabled
                    ? l10n.baota_databaseBinlogEnabled
                    : l10n.baota_databaseBinlogDisabled,
              ),
              _InfoRow(
                label: l10n.baota_databaseBinlogSize,
                value: _formatBytes('${_binlog.sizeBytes}'),
              ),
              _ActionRow(
                icon: TablerIcons.file_text,
                title: l10n.baota_databaseBinlogFiles,
                subtitle: l10n.baota_databaseBinlogFilesSubtitle,
                onTap: _binlogFiles.isEmpty ? null : _showBinlogFiles,
              ),
            ],
          ),
          if (configRows.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Section(
              title: l10n.baota_databaseConfig,
              children: [
                for (final row in configRows)
                  _InfoRow(label: row.key, value: row.value),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _Section(
            title: l10n.baota_databaseMaintenance,
            children: [
              _ActionRow(
                icon: TablerIcons.file_text,
                title: l10n.baota_databaseSlowLog,
                subtitle: l10n.baota_databaseSlowLogSubtitle,
                onTap: () => _openLog(l10n.baota_databaseSlowLog, () async {
                  final client = await ref.read(
                    baotaClientProvider(widget.serverId).future,
                  );
                  return BaotaDatabaseApi(client).getSlowLogs();
                }),
              ),
              _ActionRow(
                icon: TablerIcons.alert_triangle,
                title: l10n.baota_databaseErrorLog,
                subtitle: _errorLogPath.isEmpty
                    ? l10n.baota_databaseErrorLogSubtitle
                    : _errorLogPath,
                onTap: _errorLogPath.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: _errorLogPath),
                        );
                        if (!context.mounted) return;
                        showAppSuccessToast(
                          context.l10n.common_copiedToClipboard,
                        );
                      },
              ),
              _ActionRow(
                icon: TablerIcons.trash,
                title: l10n.baota_databaseClearBinlog,
                subtitle: l10n.baota_databaseClearBinlogSubtitle,
                destructive: true,
                onTap: _busy ? null : _clearBinlog,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _formatDuration(String seconds) {
    final value = int.tryParse(seconds);
    if (value == null || value <= 0) return seconds;
    final days = value ~/ 86400;
    final hours = (value % 86400) ~/ 3600;
    final minutes = (value % 3600) ~/ 60;
    if (days > 0) return '${days}d ${hours}h';
    if (hours > 0) return '${hours}h ${minutes}m';
    return '${minutes}m';
  }

  static String _formatBytes(String? value) {
    final bytes = double.tryParse(value ?? '');
    if (bytes == null) return value ?? '—';
    if (bytes < 1024) return '${bytes.toStringAsFixed(0)} B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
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
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.label(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          color: AppColors.tertiaryLabel(context),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? CupertinoColors.systemRed.resolveFrom(context)
        : CupertinoColors.activeBlue.resolveFrom(context);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      color: destructive ? color : AppColors.label(context),
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              TablerIcons.chevron_right,
              size: 16,
              color: AppColors.tertiaryLabel(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _BaotaLogViewerPage extends StatelessWidget {
  const _BaotaLogViewerPage({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: title,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: text));
          if (!context.mounted) return;
          showAppSuccessToast(l10n.common_copiedToClipboard);
        },
        child: const Icon(TablerIcons.copy, size: 19),
      ),
      body: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 6,
          16,
          32,
        ),
        child: Text(
          text.isEmpty ? l10n.baota_databaseLogEmpty : text,
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            fontFamily: 'monospace',
            color: AppColors.label(context),
          ),
        ),
      ),
    );
  }
}
