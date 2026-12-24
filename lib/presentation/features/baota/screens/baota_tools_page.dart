import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/api/baota/baota_https_api.dart';
import '../../../../data/dto/baota/baota_https_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/frosted_scaffold.dart';

class BaotaToolsSnapshot {
  const BaotaToolsSnapshot({
    required this.config,
    required this.crontabs,
    required this.security,
    required this.plugins,
  });

  final Map<String, dynamic> config;
  final List<dynamic> crontabs;
  final Map<String, dynamic> security;
  final List<dynamic> plugins;
}

final baotaToolsSnapshotProvider = FutureProvider.autoDispose
    .family<BaotaToolsSnapshot, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      final api = BaotaApi(client);
      Map<String, dynamic> config = const {};
      var crontabs = <dynamic>[];
      Map<String, dynamic> security = const {};
      var plugins = <dynamic>[];
      try {
        config = await api.getConcifInfo();
      } catch (_) {}
      try {
        crontabs = await api.getCrontab();
      } catch (_) {}
      try {
        security = await api.getSecurityScan();
      } catch (_) {}
      try {
        plugins = await api.getPlugins();
      } catch (_) {}
      return BaotaToolsSnapshot(
        config: config,
        crontabs: crontabs,
        security: security,
        plugins: plugins,
      );
    });

class BaotaToolsPage extends ConsumerStatefulWidget {
  const BaotaToolsPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaToolsPage> createState() => _BaotaToolsPageState();
}

class _BaotaToolsPageState extends ConsumerState<BaotaToolsPage> {
  String? _busyService;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(baotaToolsSnapshotProvider(widget.serverId));
    return FrostedScaffold(
      title: context.l10n.baotaTools_title,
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            sliver: SliverList.list(
              children: [
                if (async.isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CupertinoActivityIndicator()),
                  )
                else if (async.hasError)
                  _ErrorCard(
                    error: async.error!,
                    onRetry: () => ref.invalidate(
                      baotaToolsSnapshotProvider(widget.serverId),
                    ),
                  )
                else
                  ..._buildContent(context, async.requireValue),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildContent(BuildContext context, BaotaToolsSnapshot data) {
    return [
      _HttpsSettingsSection(serverId: widget.serverId),
      const SizedBox(height: 12),
      _SectionCard(
        title: context.l10n.baotaTools_services,
        icon: TablerIcons.server_cog,
        child: _ServiceSection(
          config: data.config,
          busyService: _busyService,
          onOperate: _operateService,
        ),
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: context.l10n.baotaTools_security,
        icon: TablerIcons.shield_check,
        child: _SecuritySection(data: data.security),
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: context.l10n.baotaTools_cronjobs,
        icon: TablerIcons.clock,
        child: _CronjobSection(crontabs: data.crontabs),
      ),
      const SizedBox(height: 12),
      _SectionCard(
        title: context.l10n.baotaTools_plugins,
        icon: TablerIcons.puzzle,
        child: _PluginSection(plugins: data.plugins),
      ),
    ];
  }

  Future<void> _operateService(String name, String type) async {
    setState(() => _busyService = name);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaApi(client).serviceAdmin(name: name, type: type);
      if (!mounted) return;
      showAppSuccessToast(context.l10n.common_saved);
      ref.invalidate(baotaToolsSnapshotProvider(widget.serverId));
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.common_requestFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busyService = null);
    }
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 17,
                color: CupertinoColors.systemGreen.resolveFrom(context),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// 面板的严格 HTTPS（HSTS）与全站 HTTP → HTTPS 跳转开关。
///
/// 功能直接内嵌在工具箱里，不再保留单独的全局 HTTPS 页面入口。
class _HttpsSettingsSection extends ConsumerStatefulWidget {
  const _HttpsSettingsSection({required this.serverId});

  final int serverId;

  @override
  ConsumerState<_HttpsSettingsSection> createState() =>
      _HttpsSettingsSectionState();
}

class _HttpsSettingsSectionState extends ConsumerState<_HttpsSettingsSection> {
  BaotaHttpsSettings _settings = const BaotaHttpsSettings();
  bool _loading = true;
  bool _hasLoaded = false;
  bool _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // 切换开关后的刷新不再闪骨架：保留当前开关，只有首次进入才显示加载圈。
    final firstLoad = !_hasLoaded;
    setState(() {
      if (firstLoad) _loading = true;
      _error = null;
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final settings = await BaotaHttpsApi(client).getSettings();
      if (!mounted) return;
      setState(() {
        _hasLoaded = true;
        _settings = settings;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _hasLoaded = true;
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _toggleStrict(bool value) async {
    if (!_settings.strictModeKnown || _busy) return;
    final l10n = context.l10n;
    if (value) {
      final confirmed = await showAppConfirmSheet(
        context,
        title: l10n.baota_httpsMode,
        content: l10n.baota_httpsModeHint,
        icon: TablerIcons.lock,
        confirmText: l10n.common_confirm,
      );
      if (!confirmed || !mounted) return;
    }
    await _apply((api) => api.setStrictMode(value));
  }

  Future<void> _toggleRedirect(bool value) async {
    if (!_settings.globalRedirectKnown) return;
    await _apply((api) => api.setGlobalRedirect(value));
  }

  Future<void> _apply(Future<void> Function(BaotaHttpsApi api) action) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await action(BaotaHttpsApi(client));
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_httpsUpdated);
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'HTTPS',
      icon: TablerIcons.shield_lock,
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l10n = context.l10n;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    // 读取失败时依旧显示两个开关（禁用 + 原因说明），和旧版面板“读不到
    // 全局跳转状态”的表现一致，而不是整块区域被一张错误说明替换掉。
    final failed = _error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (failed) ...[
          Text(
            l10n.baota_httpsLoadFailed,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              onPressed: _load,
              child: Text(
                l10n.common_retry,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        _HttpsSwitchRow(
          icon: TablerIcons.lock,
          iconColor: !failed && _settings.strictModeKnown
              ? CupertinoColors.systemGreen.resolveFrom(context)
              : AppColors.tertiaryLabel(context),
          title: l10n.baota_httpsMode,
          subtitle: !failed && _settings.strictModeKnown
              ? l10n.baota_httpsModeHint
              : l10n.baota_httpsStrictUnavailable,
          value: _settings.strictMode,
          enabled: !failed && !_busy && _settings.strictModeKnown,
          onChanged: _toggleStrict,
        ),
        Container(
          height: 0.5,
          margin: const EdgeInsets.symmetric(vertical: 2),
          color: AppColors.separator(context).withValues(alpha: 0.3),
        ),
        _HttpsSwitchRow(
          icon: TablerIcons.arrows_right_left,
          iconColor: !failed && _settings.globalRedirectKnown
              ? CupertinoColors.activeBlue.resolveFrom(context)
              : AppColors.tertiaryLabel(context),
          title: l10n.baota_httpsRedirect,
          subtitle: !failed && _settings.globalRedirectKnown
              ? l10n.baota_httpsRedirectHint
              : l10n.baota_httpsRedirectUnavailable,
          value: _settings.globalRedirect,
          enabled: !failed && !_busy && _settings.globalRedirectKnown,
          onChanged: _toggleRedirect,
        ),
        const SizedBox(height: 8),
        Row(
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
                l10n.baota_httpsEffectNote,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.45,
                  color: AppColors.tertiaryLabel(context),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HttpsSwitchRow extends StatelessWidget {
  const _HttpsSwitchRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          CupertinoSwitch(
            value: value,
            activeTrackColor: CupertinoColors.systemGreen.resolveFrom(context),
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

class _ServiceSection extends StatelessWidget {
  const _ServiceSection({
    required this.config,
    required this.busyService,
    required this.onOperate,
  });

  final Map<String, dynamic> config;
  final String? busyService;
  final Future<void> Function(String name, String type) onOperate;

  @override
  Widget build(BuildContext context) {
    final web = _map(config['web']);
    final php = config['php'];
    final mysql = _map(config['mysql']);
    final redis = _map(config['redis']);
    final memcached = _map(config['memcached']);
    final ftpd = _map(config['pure-ftpd']);

    final rows = <Widget>[
      _ServiceRow(
        name: web['type']?.toString().toUpperCase() ?? 'Web',
        version: web['version']?.toString() ?? '',
        running: web['status'] == true,
        serviceName: 'nginx',
        busy: busyService == 'nginx',
        onOperate: onOperate,
      ),
      if (php is List)
        for (final item in php.whereType<Map>())
          _ServiceRow(
            name: 'PHP ${_phpVersion(item['version'])}',
            version: '',
            running: item['status'] == true,
            serviceName: _phpServiceName(item['version']),
            busy:
                _phpServiceName(item['version']).isNotEmpty &&
                busyService == _phpServiceName(item['version']),
            onOperate: onOperate,
          ),
      if (mysql['setup'] == true)
        _ServiceRow(
          name: 'MySQL',
          version: mysql['version']?.toString() ?? '',
          running: mysql['status'] == true,
          serviceName: 'mysqld',
          busy: busyService == 'mysqld',
          onOperate: onOperate,
        ),
      if (redis['setup'] == true)
        _ServiceRow(
          name: 'Redis',
          version: redis['version']?.toString() ?? '',
          running: redis['status'] == true,
          serviceName: 'redis',
          busy: busyService == 'redis',
          onOperate: onOperate,
        ),
      if (memcached['setup'] == true)
        _ServiceRow(
          name: 'Memcached',
          version: memcached['version']?.toString() ?? '',
          running: memcached['status'] == true,
          serviceName: 'memcached',
          busy: busyService == 'memcached',
          onOperate: onOperate,
        ),
      if (ftpd['setup'] == true)
        _ServiceRow(
          name: 'Pure-FTPd',
          version: ftpd['version']?.toString() ?? '',
          running: ftpd['status'] == true,
          serviceName: 'pure-ftpd',
          busy: busyService == 'pure-ftpd',
          onOperate: onOperate,
        ),
    ];

    if (rows.isEmpty) {
      return Text(
        context.l10n.baotaTools_unsupported,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.secondaryLabel(context),
        ),
      );
    }
    return Column(children: rows);
  }

  static Map<String, dynamic> _map(Object? value) {
    return value is Map ? Map<String, dynamic>.from(value) : const {};
  }

  /// 面板可能返回 74 或 7.4，界面统一显示 7.4。
  static String _phpVersion(Object? value) {
    final text = '${value ?? ''}'.trim();
    if (RegExp(r'^\d{2}$').hasMatch(text)) {
      return '${text[0]}.${text[1]}';
    }
    return text;
  }

  /// ServiceAdmin 的 PHP 服务名是 php-fpm-<版本号>；版本缺失时返回空串，
  /// 该行只展示状态、不提供启停按钮。
  static String _phpServiceName(Object? value) {
    final digits = '${value ?? ''}'.replaceAll('.', '').trim();
    return digits.isEmpty ? '' : 'php-fpm-$digits';
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.name,
    required this.version,
    required this.running,
    required this.serviceName,
    required this.busy,
    required this.onOperate,
  });

  final String name;
  final String version;
  final bool running;
  final String serviceName;
  final bool busy;
  final Future<void> Function(String name, String type) onOperate;

  @override
  Widget build(BuildContext context) {
    final color = running
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : CupertinoColors.systemGrey.resolveFrom(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              version.isEmpty ? name : '$name · $version',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.label(context),
              ),
            ),
          ),
          if (busy)
            const CupertinoActivityIndicator(radius: 7)
          else if (serviceName.isNotEmpty) ...[
            _MiniButton(
              label: running ? '重启' : '启动',
              onTap: () =>
                  onOperate(serviceName, running ? 'restart' : 'start'),
            ),
            if (running) ...[
              const SizedBox(width: 6),
              _MiniButton(
                label: '停止',
                destructive: true,
                onTap: () => onOperate(serviceName, 'stop'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final String label;
  final VoidCallback onTap;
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _SecuritySection extends StatelessWidget {
  const _SecuritySection({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final items = data['security'];
    final risks = data['risk'];
    final list = <Map<String, dynamic>>[
      if (items is List)
        for (final item in items.whereType<Map>())
          Map<String, dynamic>.from(item),
      if (risks is List)
        for (final item in risks.whereType<Map>())
          Map<String, dynamic>.from(item),
    ];
    final score = data['score'];
    if (list.isEmpty) {
      return Text(
        context.l10n.baotaTools_unsupported,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.secondaryLabel(context),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (score != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '安全评分 $score',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.label(context),
              ),
            ),
          ),
        for (final item in list.take(6))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 5),
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: CupertinoColors.systemOrange.resolveFrom(context),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item['title']?.toString() ??
                        item['name']?.toString() ??
                        context.l10n.common_unknown,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CronjobSection extends StatelessWidget {
  const _CronjobSection({required this.crontabs});

  final List<dynamic> crontabs;

  @override
  Widget build(BuildContext context) {
    if (crontabs.isEmpty) {
      return Text(
        context.l10n.baotaTools_unsupported,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.secondaryLabel(context),
        ),
      );
    }
    return Column(
      children: [
        for (final item in crontabs.whereType<Map>().take(8))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Icon(
                  item['status'] == 1
                      ? TablerIcons.circle_check
                      : TablerIcons.player_pause,
                  size: 15,
                  color: item['status'] == 1
                      ? CupertinoColors.systemGreen.resolveFrom(context)
                      : AppColors.tertiaryLabel(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item['name']?.toString() ?? item['rname']?.toString() ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
                Text(
                  item['type']?.toString() ?? '',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PluginSection extends StatelessWidget {
  const _PluginSection({required this.plugins});

  final List<dynamic> plugins;

  @override
  Widget build(BuildContext context) {
    final installed = plugins
        .whereType<Map>()
        .where((p) => p['setup'] == true || p['setup'] == 1)
        .toList(growable: false);
    final list = installed.isEmpty
        ? plugins.whereType<Map>().take(5).toList(growable: false)
        : installed;
    if (list.isEmpty) {
      return Text(
        context.l10n.baotaTools_unsupported,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.secondaryLabel(context),
        ),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final plugin in list)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(
                context,
              ).withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              plugin['title']?.toString() ?? plugin['name']?.toString() ?? '',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
      ],
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            '$error',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 12),
          CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: onRetry,
            child: Text(context.l10n.common_retry),
          ),
        ],
      ),
    );
  }
}
