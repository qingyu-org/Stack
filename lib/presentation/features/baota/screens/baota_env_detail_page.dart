import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_file_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_code_editor.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/status_pill.dart';
import '../models/baota_env_service.dart';
import '../providers/baota_providers.dart';

/// Nginx / MySQL / Redis / PHP 的通用服务详情。
///
/// 只读取已确认的配置文件与日志路径；读取失败或面板未返回路径时给出明确
/// 提示，不猜测内容。配置目前为只读预览，修改与重载分离。
class BaotaEnvDetailPage extends ConsumerStatefulWidget {
  const BaotaEnvDetailPage({
    super.key,
    required this.serverId,
    required this.service,
  });

  final int serverId;
  final BaotaEnvService service;

  @override
  ConsumerState<BaotaEnvDetailPage> createState() => _BaotaEnvDetailPageState();
}

class _BaotaEnvDetailPageState extends ConsumerState<BaotaEnvDetailPage> {
  String? _busy;

  BaotaEnvService _current(BaotaEnvService fallback) {
    final config = ref
        .watch(baotaEnvironmentProvider(widget.serverId))
        .valueOrNull;
    if (config == null) return fallback;
    return BaotaEnvService.parseAll(config).firstWhere(
      (item) => item.service == fallback.service,
      orElse: () => fallback,
    );
  }

  Future<void> _operate(BaotaEnvService service, String type) async {
    if (_busy != null) return;
    setState(() => _busy = type);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaApi(client).serviceAdmin(name: service.service, type: type);
      if (!mounted) return;
      ref.invalidate(baotaEnvironmentProvider(widget.serverId));
      showAppSuccessToast(switch (type) {
        'start' => context.l10n.baota_envStarted,
        'stop' => context.l10n.baota_envStopped,
        'reload' => context.l10n.baota_envDetailReloaded,
        _ => context.l10n.baota_envRestarted,
      });
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  String? _configPath(BaotaEnvService service) {
    return switch (service.kind) {
      'nginx' => '/www/server/nginx/conf/nginx.conf',
      'mysql' => '/etc/my.cnf',
      'redis' => '/www/server/redis/redis.conf',
      'php' =>
        service.phpDigits == null
            ? null
            : '/www/server/php/${service.phpDigits}/etc/php.ini',
      _ => null,
    };
  }

  String? _directLogPath(BaotaEnvService service) {
    return switch (service.kind) {
      'nginx' => '/www/wwwlogs/nginx_error.log',
      'redis' => '/www/server/redis/redis.log',
      'php' =>
        service.phpDigits == null
            ? null
            : '/www/server/php/${service.phpDigits}/var/log/php-fpm.log',
      _ => null,
    };
  }

  Future<String?> _logPath(BaotaEnvService service) async {
    final direct = _directLogPath(service);
    if (direct != null) return direct;
    if (service.kind != 'mysql') return null;
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final path = await BaotaApi(client).getMysqlErrorLogPath();
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  Future<void> _openConfig(BaotaEnvService service) async {
    final path = _configPath(service);
    if (path == null) {
      showAppWarningToast(context.l10n.baota_envDetailNoConfig);
      return;
    }
    await _openFile(
      service,
      title: context.l10n.baota_envDetailConfig,
      language: service.kind == 'nginx' ? 'nginx' : 'ini',
      paths: service.kind == 'mysql'
          ? [path, '/www/server/mysql/etc/my.cnf']
          : [path],
      tailOnly: false,
    );
  }

  Future<void> _openLog(BaotaEnvService service) async {
    final path = await _logPath(service);
    if (!mounted) return;
    if (path == null || path.isEmpty) {
      showAppWarningToast(context.l10n.baota_envDetailNoLog);
      return;
    }
    await _openFile(
      service,
      title: context.l10n.baota_envDetailErrorLog,
      language: 'bash',
      paths: [path],
      tailOnly: true,
    );
  }

  Future<void> _openFile(
    BaotaEnvService service, {
    required String title,
    required String language,
    required List<String> paths,
    required bool tailOnly,
  }) async {
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final api = BaotaFileApi(client);
      String? content;
      Object? lastError;
      String? usedPath;
      for (final path in paths) {
        try {
          final body = await api.getFileBody(path);
          content = body.data;
          usedPath = path;
          break;
        } catch (error) {
          lastError = error;
        }
      }
      if (!mounted) return;
      if (content == null) {
        showAppErrorToast(
          context.l10n.baota_envDetailOpenFailed,
          description: '$lastError',
        );
        return;
      }
      if (tailOnly && content.length > 200000) {
        content = content.substring(content.length - 200000);
      }
      await showAppCodeEditorSheet(
        context,
        title: title,
        subtitle:
            '${usedPath ?? paths.first} · ${context.l10n.baota_envDetailReadOnly}',
        initialContent: content,
        language: language,
      );
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_envDetailOpenFailed,
        description: '$error',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final service = _current(widget.service);
    final color = CupertinoDynamicColor.resolve(service.color, context);
    final running = service.running;
    final busy = _busy != null;
    return FrostedScaffold(
      title: service.version.isEmpty
          ? service.name
          : '${service.name} ${service.version}',
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: () =>
                ref.invalidate(baotaEnvironmentProvider(widget.serverId)),
          ),
        ],
      ),
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          10,
          FrostedScaffold.contentTopPadding(context) + 16,
          10,
          32,
        ),
        children: [
          PanelListCard(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(service.icon, size: 24, color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            service.version.isEmpty
                                ? service.name
                                : '${service.name} · ${service.version}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.label(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            service.service,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.tertiaryLabel(context),
                            ),
                          ),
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
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        running ? l10n.baota_stop : l10n.baota_start,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ),
                    if (busy)
                      const CupertinoActivityIndicator(radius: 8)
                    else ...[
                      if (running)
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          minimumSize: Size.zero,
                          color: AppColors.tertiaryBackground(
                            context,
                          ).withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(8),
                          onPressed: () => _operate(service, 'reload'),
                          child: Text(
                            l10n.baota_envDetailReload,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      const SizedBox(width: 8),
                      CupertinoSwitch(
                        value: running,
                        onChanged: (value) =>
                            _operate(service, value ? 'start' : 'stop'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _FileRow(
            icon: TablerIcons.file_code,
            title: l10n.baota_envDetailConfig,
            subtitle: _configPath(service) ?? l10n.baota_envDetailNoConfig,
            enabled: _configPath(service) != null,
            onTap: () => _openConfig(service),
          ),
          const SizedBox(height: 10),
          _FileRow(
            icon: TablerIcons.file_text,
            title: l10n.baota_envDetailErrorLog,
            subtitle:
                _directLogPath(service) ??
                (service.kind == 'mysql'
                    ? l10n.baota_envDetailView
                    : l10n.baota_envDetailNoLog),
            enabled: _directLogPath(service) != null || service.kind == 'mysql',
            onTap: () => _openLog(service),
          ),
          const SizedBox(height: 10),
          PanelListCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              children: [
                _InfoRow(
                  label: l10n.baota_envDetailService,
                  value: service.service,
                ),
                _InfoRow(
                  label: l10n.baota_envDetailVersion,
                  value: service.version.isEmpty ? '—' : service.version,
                ),
                _InfoRow(
                  label: l10n.baota_envDetailStatus,
                  value: running
                      ? l10n.baota_statusRunning
                      : l10n.baota_statusStopped,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PanelListCard(
      onTap: enabled ? onTap : null,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.secondaryLabel(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: enabled
                        ? AppColors.label(context)
                        : AppColors.tertiaryLabel(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontFamily: 'monospace',
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          if (enabled)
            Icon(
              TablerIcons.chevron_right,
              size: 16,
              color: AppColors.tertiaryLabel(context),
            ),
        ],
      ),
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
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(fontSize: 12, color: AppColors.label(context)),
          ),
        ],
      ),
    );
  }
}
