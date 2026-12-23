import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota_api.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../providers/baota_providers.dart';

/// 宝塔新建站点：静态、PHP 与反向代理三种类型。
///
/// 官方 `AddSite` 只接受 PHP / 纯静态；反向代理走独立的
/// `/mod/proxy/com/create/stype`。Node / Java / Python / Go 属于面板的
/// 项目模块，不在本页范围内，避免把不存在的 `AddSite` 类型发给面板。
class BaotaSiteCreatePage extends ConsumerStatefulWidget {
  const BaotaSiteCreatePage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaSiteCreatePage> createState() =>
      _BaotaSiteCreatePageState();
}

class _BaotaSiteCreatePageState extends ConsumerState<BaotaSiteCreatePage> {
  final _domainController = TextEditingController();
  final _otherDomainsController = TextEditingController();
  final _pathController = TextEditingController();
  final _portController = TextEditingController(text: '80');
  final _remarkController = TextEditingController();
  final _proxyTargetController = TextEditingController();
  final _proxyPathController = TextEditingController(text: '/');

  String _type = 'php';
  String _phpVersion = '82';
  List<String> _phpVersions = const [];
  bool _createFtp = false;
  bool _createDatabase = false;
  bool _submitting = false;

  bool get _canCreateDatabase {
    final state = ref
        .read(baotaDatabaseServiceProvider(widget.serverId))
        .valueOrNull;
    return state == null || state.running;
  }

  @override
  void initState() {
    super.initState();
    _loadPhpVersions();
  }

  @override
  void dispose() {
    _domainController.dispose();
    _otherDomainsController.dispose();
    _pathController.dispose();
    _portController.dispose();
    _remarkController.dispose();
    _proxyTargetController.dispose();
    _proxyPathController.dispose();
    super.dispose();
  }

  Future<void> _loadPhpVersions() async {
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final data = await BaotaApi(client).getPhpVersions();
      final versions = <String>[];
      for (final item in data.whereType<Map>()) {
        final version = item['version']?.toString().trim() ?? '';
        final status = item['status'];
        final enabled = status != false && status != 0 && status != '0';
        if (enabled && version.isNotEmpty && version != '00') {
          versions.add(version);
        }
      }
      if (!mounted) return;
      setState(() {
        _phpVersions = versions.isEmpty
            ? const ['84', '83', '82', '81', '80', '74']
            : versions;
        if (!_phpVersions.contains(_phpVersion)) {
          _phpVersion = _phpVersions.first;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phpVersions = const ['84', '83', '82', '81', '80', '74'];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mysqlState = ref
        .watch(baotaDatabaseServiceProvider(widget.serverId))
        .valueOrNull;
    final canCreateDatabase = mysqlState == null || mysqlState.running;
    if (!canCreateDatabase && _createDatabase) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _createDatabase) {
          setState(() => _createDatabase = false);
        }
      });
    }
    return FrostedScaffold(
      title: l10n.baota_siteCreateTitle,
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 8,
          16,
          40,
        ),
        children: [
          CupertinoSlidingSegmentedControl<String>(
            groupValue: _type,
            onValueChanged: (value) {
              if (value == null) return;
              setState(() {
                _type = value;
                // 静态站点不支持同时创建数据库，切到静态时清掉该选项。
                if (value == 'static') _createDatabase = false;
              });
            },
            children: {
              'static': Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 5,
                ),
                child: Text(l10n.baota_siteCreateStatic),
              ),
              'php': Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 5,
                ),
                child: Text('PHP'),
              ),
              'proxy': Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 5,
                ),
                child: Text(l10n.baota_siteCreateProxy),
              ),
            },
          ),
          const SizedBox(height: 16),
          _Card(
            children: [
              _Field(
                controller: _domainController,
                label: l10n.baota_siteCreateDomain,
                placeholder: 'example.com',
                keyboardType: TextInputType.url,
              ),
              const SizedBox(height: 12),
              _Field(
                controller: _otherDomainsController,
                label: l10n.baota_siteCreateOtherDomains,
                placeholder: 'www.example.com',
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              _Field(
                controller: _pathController,
                label: l10n.baota_siteCreatePath,
                placeholder: '/www/wwwroot/example.com',
              ),
              const SizedBox(height: 12),
              _Field(
                controller: _portController,
                label: l10n.baota_siteCreatePort,
                placeholder: '80',
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              _Field(
                controller: _remarkController,
                label: l10n.baota_siteCreateRemark,
                placeholder: '',
              ),
            ],
          ),
          if (_type == 'php') ...[
            const SizedBox(height: 12),
            _Card(
              children: [
                Text(
                  l10n.baota_sitePhpVersion,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final version in _phpVersions)
                      _VersionChip(
                        label: 'PHP ${_displayVersion(version)}',
                        selected: version == _phpVersion,
                        onTap: () => setState(() => _phpVersion = version),
                      ),
                  ],
                ),
              ],
            ),
          ],
          if (_type == 'proxy') ...[
            const SizedBox(height: 12),
            _Card(
              children: [
                _Field(
                  controller: _proxyTargetController,
                  label: l10n.baota_siteCreateProxyTarget,
                  placeholder: 'http://127.0.0.1:3000',
                  keyboardType: TextInputType.url,
                ),
                const SizedBox(height: 12),
                _Field(
                  controller: _proxyPathController,
                  label: l10n.baota_siteCreateProxyPath,
                  placeholder: '/',
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.baota_siteCreateProxyHint,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ],
          if (_type != 'proxy') ...[
            const SizedBox(height: 12),
            _Card(
              children: [
                _SwitchLine(
                  label: 'FTP',
                  value: _createFtp,
                  onChanged: (value) => setState(() => _createFtp = value),
                ),
                if (_type == 'php') ...[
                  const SizedBox(height: 6),
                  _SwitchLine(
                    label: canCreateDatabase
                        ? l10n.baota_siteCreateDatabase
                        : l10n.baota_siteCreateDatabaseUnavailable,
                    value: canCreateDatabase && _createDatabase,
                    enabled: canCreateDatabase,
                    onChanged: (value) =>
                        setState(() => _createDatabase = value),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 20),
          CupertinoButton.filled(
            borderRadius: BorderRadius.circular(14),
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const CupertinoActivityIndicator(
                    radius: 9,
                    color: CupertinoColors.white,
                  )
                : Text(l10n.baota_siteCreateSubmit),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final domain = _domainController.text.trim();
    if (domain.isEmpty) {
      showAppErrorToast(l10n.baota_siteCreateDomainRequired);
      return;
    }
    final others = _otherDomainsController.text
        .split(RegExp(r'[\n,，\s]+'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty && value != domain)
        .toList(growable: false);
    final path = _pathController.text.trim().isEmpty
        ? '/www/wwwroot/$domain'
        : _pathController.text.trim();
    final port = int.tryParse(_portController.text.trim()) ?? 80;

    setState(() => _submitting = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      if (_type == 'proxy') {
        final target = _proxyTargetController.text.trim();
        if (target.isEmpty) {
          showAppErrorToast(l10n.baota_siteCreateProxyTarget);
          return;
        }
        await client.post('/mod/proxy/com/create/stype', {
          'action': 'create',
          'domains': [domain, ...others].join('\n'),
          'proxy_pass': target,
          'proxy_path': _proxyPathController.text.trim().isEmpty
              ? '/'
              : _proxyPathController.text.trim(),
          'remark': _remarkController.text.trim(),
        }, true);
      } else {
        final api = BaotaApi(client);
        BaotaAddSiteResult result;
        try {
          result = await api.addSite(
            domain: domain,
            otherDomains: others,
            path: path,
            type: _type == 'php' ? 'PHP' : '',
            phpVersion: _type == 'php' ? _phpVersion : '00',
            port: port <= 0 ? 80 : port,
            remark: _remarkController.text.trim(),
            createFtp: _createFtp,
            createDatabase:
                _type == 'php' && _canCreateDatabase && _createDatabase,
          );
        } catch (error) {
          // 部分宝塔版本创建成功仍返回 404/空响应；以站点列表回查为准。
          final page = await api.searchSites(search: domain, limit: 50);
          final created = page.rows.any(
            (row) => '${row["name"] ?? ""}'.trim() == domain,
          );
          if (!created) rethrow;
          result = const BaotaAddSiteResult(siteStatus: true);
        }
        if (!result.siteStatus) {
          final page = await api.searchSites(search: domain, limit: 50);
          final created = page.rows.any(
            (row) => '${row["name"] ?? ""}'.trim() == domain,
          );
          if (!created) {
            throw Exception(
              result.message.isEmpty
                  ? l10n.baota_operationFailed
                  : result.message,
            );
          }
        }
      }
      if (!mounted) return;
      ref.invalidate(baotaSitesProvider(widget.serverId));
      ref.invalidate(baotaOverviewProvider(widget.serverId));
      showAppSuccessToast(l10n.baota_siteCreateSuccess);
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  static String _displayVersion(String version) {
    if (RegExp(r'^\d{2}$').hasMatch(version)) {
      return '${version[0]}.${version[1]}';
    }
    return version;
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.placeholder = '',
    this.keyboardType,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final String placeholder;
  final TextInputType? keyboardType;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        CupertinoTextField(
          controller: controller,
          placeholder: placeholder,
          keyboardType: keyboardType,
          maxLines: maxLines,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ],
    );
  }
}

class _SwitchLine extends StatelessWidget {
  const _SwitchLine({
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: enabled
                  ? AppColors.label(context)
                  : AppColors.tertiaryLabel(context),
            ),
          ),
        ),
        CupertinoSwitch(
          value: value,
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}

class _VersionChip extends StatelessWidget {
  const _VersionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.14)
              : AppColors.tertiaryBackground(context).withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.55)
                : AppColors.separator(context).withValues(alpha: 0.2),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? accent : AppColors.label(context),
          ),
        ),
      ),
    );
  }
}
