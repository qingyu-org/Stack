import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota_api.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';

/// 宝塔环境管理：Nginx、PHP、MySQL、Redis、Memcached 与 Pure-FTPd。
///
/// 数据来自 `/system?action=GetConcifInfo`，启停走 `ServiceAdmin`。
class BaotaEnvironmentPage extends ConsumerStatefulWidget {
  const BaotaEnvironmentPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaEnvironmentPage> createState() =>
      _BaotaEnvironmentPageState();
}

class _BaotaEnvironmentPageState extends ConsumerState<BaotaEnvironmentPage> {
  String? _busyService;

  Future<void> _operate(_EnvService service, String type) async {
    if (_busyService != null) return;
    setState(() => _busyService = service.service);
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
        _ => context.l10n.baota_envRestarted,
      });
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busyService = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaEnvironmentProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_envTitle,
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
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: FrostedScaffold.contentTopPadding(context) + 8,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
            sliver: async.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 5,
                itemHeight: 70,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.server_cog,
                    title: l10n.baota_envLoadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () => ref.invalidate(
                      baotaEnvironmentProvider(widget.serverId),
                    ),
                  ),
                ),
              ),
              data: (config) {
                final services = _parseServices(config);
                if (services.isEmpty) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 48),
                      child: AppEmptyState(
                        icon: TablerIcons.package_off,
                        title: l10n.baota_envEmpty,
                      ),
                    ),
                  );
                }
                return SliverList.list(
                  children: [
                    for (final service in services)
                      _ServiceCard(
                        service: service,
                        busy: _busyService == service.service,
                        onOperate: (type) => _operate(service, type),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static List<_EnvService> _parseServices(Map<String, dynamic> config) {
    final services = <_EnvService>[];
    final web = _map(config['web']);
    if (web.isNotEmpty) {
      services.add(
        _EnvService(
          name: '${web['type'] ?? 'Web'}'.toUpperCase(),
          version: '${web['version'] ?? ''}',
          running: web['status'] == true,
          service: 'nginx',
          icon: TablerIcons.world_www,
          color: CupertinoColors.systemGreen,
        ),
      );
    }
    final php = config['php'];
    if (php is List) {
      for (final item in php.whereType<Map>()) {
        final map = Map<String, dynamic>.from(item);
        final version = '${map['version'] ?? ''}'.trim();
        // ServiceAdmin 的 PHP 服务名是 php-fpm-<版本号>（如 php-fpm-82）；
        // 只用 `php` 会操作默认版本，多版本共存时容易启停错对象。
        // 版本缺失时无法确定服务名，直接跳过，避免对错误的服务发起启停。
        final digits = version.replaceAll('.', '');
        if (digits.isEmpty) continue;
        final serviceName = 'php-fpm-$digits';
        // 面板有时返回 74，有时返回 7.4；展示统一成 7.4。
        final displayVersion = RegExp(r'^\d{2}$').hasMatch(version)
            ? '${version[0]}.${version[1]}'
            : version;
        services.add(
          _EnvService(
            name: 'PHP',
            version: displayVersion,
            running: map['status'] == true,
            service: serviceName,
            icon: TablerIcons.brand_php,
            color: CupertinoColors.systemIndigo,
          ),
        );
      }
    }
    void addDatabase(String key, String label, IconData icon, Color color) {
      final map = _map(config[key]);
      if (map['setup'] != true) return;
      services.add(
        _EnvService(
          name: label,
          version: '${map['version'] ?? ''}',
          running: map['status'] == true,
          service: key == 'mysql' ? 'mysqld' : key,
          icon: icon,
          color: color,
        ),
      );
    }

    addDatabase(
      'mysql',
      'MySQL',
      TablerIcons.database,
      CupertinoColors.systemBlue,
    );
    addDatabase(
      'redis',
      'Redis',
      TablerIcons.stack_2,
      CupertinoColors.systemRed,
    );
    addDatabase(
      'memcached',
      'Memcached',
      TablerIcons.bolt,
      CupertinoColors.systemOrange,
    );
    addDatabase(
      'pure-ftpd',
      'Pure-FTPd',
      TablerIcons.folder_share,
      CupertinoColors.systemTeal,
    );
    return services;
  }

  static Map<String, dynamic> _map(Object? value) {
    return value is Map ? Map<String, dynamic>.from(value) : const {};
  }
}

class _EnvService {
  const _EnvService({
    required this.name,
    required this.version,
    required this.running,
    required this.service,
    required this.icon,
    required this.color,
  });

  final String name;
  final String version;
  final bool running;
  final String service;
  final IconData icon;
  final Color color;
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.service,
    required this.busy,
    required this.onOperate,
  });

  final _EnvService service;
  final bool busy;
  final ValueChanged<String> onOperate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = CupertinoDynamicColor.resolve(service.color, context);
    return PanelListCard(
      onTap: busy ? null : () => _showActions(context),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(service.icon, size: 19, color: color),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service.version.isEmpty
                      ? service.name
                      : '${service.name} · ${service.version}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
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
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            StatusPill(
              label: service.running
                  ? l10n.baota_statusRunning
                  : l10n.baota_statusStopped,
              active: service.running,
            ),
          const SizedBox(width: 4),
          Icon(
            TablerIcons.dots_vertical,
            size: 18,
            color: AppColors.tertiaryLabel(context),
          ),
        ],
      ),
    );
  }

  Future<void> _showActions(BuildContext context) async {
    final l10n = context.l10n;
    final type = await showCupertinoModalPopup<String>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(
          service.version.isEmpty
              ? service.name
              : '${service.name} ${service.version}',
        ),
        actions: [
          if (service.running) ...[
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(sheetContext).pop('restart'),
              child: Text(l10n.baota_envRestart),
            ),
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.of(sheetContext).pop('stop'),
              child: Text(l10n.baota_stop),
            ),
          ] else
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(sheetContext).pop('start'),
              child: Text(l10n.baota_start),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(l10n.common_cancel),
        ),
      ),
    );
    if (type != null) onOperate(type);
  }
}
