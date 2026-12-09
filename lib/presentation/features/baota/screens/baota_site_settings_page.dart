import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_site_extra_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_site_settings_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_site_advanced_sections.dart';
import 'baota_backups_page.dart';
import 'baota_site_rewrite_page.dart';

/// 宝塔站点高级设置：PHP 版本、默认文档、运行目录、限流与密码访问。
///
/// 这些配置在面板里分散在多个 action，集中在一页可以避免用户来回跳转；
/// 每次保存后重新拉取快照，避免本地状态与面板配置分叉。
class BaotaSiteSettingsPage extends ConsumerWidget {
  const BaotaSiteSettingsPage({
    super.key,
    required this.serverId,
    required this.websiteId,
    required this.siteName,
  });

  final int serverId;
  final int websiteId;
  final String siteName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final key = (serverId: serverId, websiteId: websiteId, siteName: siteName);
    final async = ref.watch(baotaSiteSettingsProvider(key));
    return FrostedScaffold(
      title: l10n.baota_siteSettingsTitle,
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: () => ref.invalidate(baotaSiteSettingsProvider(key)),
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            sliver: async.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 5,
                itemHeight: 96,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.settings,
                    title: l10n.baota_siteSettingsLoadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () =>
                        ref.invalidate(baotaSiteSettingsProvider(key)),
                  ),
                ),
              ),
              data: (settings) => SliverToBoxAdapter(
                child: _SettingsBody(
                  key: ValueKey(
                    Object.hashAll([
                      settings.phpVersion,
                      settings.indexFiles,
                      settings.runPath,
                      settings.perServerLimit,
                      settings.perIpLimit,
                      settings.rateKb,
                      settings.passwordEnabled,
                    ]),
                  ),
                  serverId: serverId,
                  websiteId: websiteId,
                  siteName: siteName,
                  settings: settings,
                  onSaved: () => ref.invalidate(baotaSiteSettingsProvider(key)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsBody extends ConsumerStatefulWidget {
  const _SettingsBody({
    super.key,
    required this.serverId,
    required this.websiteId,
    required this.siteName,
    required this.settings,
    required this.onSaved,
  });

  final int serverId;
  final int websiteId;
  final String siteName;
  final BaotaSiteSettings settings;
  final VoidCallback onSaved;

  @override
  ConsumerState<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends ConsumerState<_SettingsBody> {
  late List<String> _indexFiles;
  late String _runPath;
  late final TextEditingController _perServerController;
  late final TextEditingController _perIpController;
  late final TextEditingController _rateController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late bool _passwordEnabled;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _indexFiles = [...widget.settings.indexFiles];
    _runPath = widget.settings.runPath;
    _perServerController = TextEditingController(
      text: '${widget.settings.perServerLimit}',
    );
    _perIpController = TextEditingController(
      text: '${widget.settings.perIpLimit}',
    );
    _rateController = TextEditingController(text: '${widget.settings.rateKb}');
    _usernameController = TextEditingController();
    _passwordController = TextEditingController();
    _passwordEnabled = widget.settings.passwordEnabled;
  }

  @override
  void dispose() {
    _perServerController.dispose();
    _perIpController.dispose();
    _rateController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<BaotaApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaApi(client);
  }

  void _retry() {
    ref.invalidate(
      baotaSiteSettingsProvider((
        serverId: widget.serverId,
        websiteId: widget.websiteId,
        siteName: widget.siteName,
      )),
    );
  }

  Future<bool> _run(
    String busyKey,
    Future<void> Function(BaotaApi api) action,
  ) async {
    if (_busy != null) return false;
    setState(() => _busy = busyKey);
    try {
      await action(await _api());
      if (!mounted) return false;
      showAppSuccessToast(context.l10n.baota_siteSettingsSaved);
      widget.onSaved();
      return true;
    } catch (error) {
      if (mounted) {
        showAppErrorToast(
          context.l10n.baota_operationFailed,
          description: '$error',
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PhpVersionCard(
          settings: widget.settings,
          busy: _busy == 'php',
          onTap: widget.settings.phpLoaded && widget.settings.phpVersionsLoaded
              ? _pickPhpVersion
              : _retry,
        ),
        const SizedBox(height: 16),
        PanelListCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              _SettingsActionRow(
                icon: TablerIcons.wand,
                label: l10n.baota_rewriteTitle,
                subtitle: l10n.baota_rewriteSubtitle,
                onTap: _openRewrite,
              ),
              const _SettingsDivider(),
              _SettingsActionRow(
                icon: TablerIcons.database_export,
                label: l10n.baota_backupNow,
                subtitle: l10n.baota_backupNowSubtitle,
                busy: _busy == 'backup',
                onTap: _backupNow,
              ),
              const _SettingsDivider(),
              _SettingsActionRow(
                icon: TablerIcons.history,
                label: l10n.baota_backupTitle,
                subtitle: l10n.baota_backupListSubtitle,
                onTap: _openBackups,
              ),
              const _SettingsDivider(),
              _SettingsActionRow(
                icon: TablerIcons.calendar_event,
                label: l10n.baota_siteEdate,
                subtitle: l10n.baota_siteEdateSubtitle,
                busy: _busy == 'edate',
                onTap: _setEdate,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionLabel(text: l10n.baota_siteDefaultDocs),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.settings.indexLoaded)
                _SectionUnavailable(onRetry: _retry)
              else ...[
                Text(
                  l10n.baota_siteDefaultDocsHint,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _indexFiles.length; i++)
                      _DocChip(
                        name: _indexFiles[i],
                        onDelete: _busy == 'index'
                            ? null
                            : () => setState(() => _indexFiles.removeAt(i)),
                      ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      color: CupertinoColors.activeBlue
                          .resolveFrom(context)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(9),
                      onPressed: _busy == 'index' ? null : _addDocument,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(TablerIcons.plus, size: 13),
                          const SizedBox(width: 4),
                          Text(
                            l10n.baota_siteAddDocument,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _SaveButton(
                  busy: _busy == 'index',
                  onPressed: _indexFiles.isEmpty ? null : _saveIndex,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionLabel(text: l10n.baota_siteRunDirectory),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.settings.runPathLoaded)
                _SectionUnavailable(onRetry: _retry)
              else ...[
                Text(
                  l10n.baota_siteRunDirectoryHint,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final dir in widget.settings.runDirs)
                      _ChoicePill(
                        label: dir,
                        selected: dir == _runPath,
                        onTap: () => setState(() => _runPath = dir),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _SaveButton(busy: _busy == 'runPath', onPressed: _saveRunPath),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionLabel(text: l10n.baota_siteLimit),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.settings.limitLoaded)
                _SectionUnavailable(onRetry: _retry)
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: _NumberField(
                        label: l10n.baota_siteLimitPerServer,
                        controller: _perServerController,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumberField(
                        label: l10n.baota_siteLimitPerIp,
                        controller: _perIpController,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumberField(
                        label: l10n.baota_siteLimitRate,
                        controller: _rateController,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SaveButton(
                        busy: _busy == 'limit',
                        onPressed: _saveLimit,
                      ),
                    ),
                    if (widget.settings.limitEnabled) ...[
                      const SizedBox(width: 10),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        minimumSize: Size.zero,
                        color: CupertinoColors.systemRed
                            .resolveFrom(context)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(9),
                        onPressed: _busy == 'limit' ? null : _disableLimit,
                        child: Text(
                          l10n.baota_siteLimitDisable,
                          style: TextStyle(
                            fontSize: 12,
                            color: CupertinoColors.systemRed.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionLabel(text: l10n.baota_sitePassword),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.settings.passwordLoaded)
                _SectionUnavailable(onRetry: _retry)
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _passwordEnabled
                            ? l10n.baota_siteSettingsOn
                            : l10n.baota_siteSettingsNone,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    if (_busy == 'pwd')
                      const CupertinoActivityIndicator(radius: 8)
                    else
                      CupertinoSwitch(
                        value: _passwordEnabled,
                        onChanged: _togglePassword,
                      ),
                  ],
                ),
                if (_passwordEnabled) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.baota_sitePasswordHint,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _TextField(
                          controller: _usernameController,
                          label: l10n.baota_siteUsername,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _TextField(
                          controller: _passwordController,
                          label: l10n.baota_sitePasswordField,
                          obscure: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _SaveButton(busy: _busy == 'pwd', onPressed: _savePassword),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        BaotaSite301Section(
          serverId: widget.serverId,
          siteName: widget.siteName,
        ),
        const SizedBox(height: 16),
        BaotaSiteRedirectSection(
          serverId: widget.serverId,
          siteName: widget.siteName,
        ),
        const SizedBox(height: 16),
        BaotaSiteProxySection(
          serverId: widget.serverId,
          siteName: widget.siteName,
        ),
      ],
    );
  }

  Future<void> _openRewrite() {
    return Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaSiteRewritePage(
          serverId: widget.serverId,
          siteName: widget.siteName,
        ),
      ),
    );
  }

  Future<void> _openBackups() {
    return Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaBackupsPage(serverId: widget.serverId),
      ),
    );
  }

  Future<void> _setEdate() async {
    if (_busy != null) return;
    final l10n = context.l10n;
    final controller = TextEditingController(text: '0000-00-00');
    try {
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_siteEdate,
          subtitle: l10n.baota_siteEdateHint,
          icon: TablerIcons.calendar_event,
          fields: [
            PanelFormField(
              controller: controller,
              label: l10n.baota_siteEdateField,
              placeholder: '2026-12-31',
              autofocus: true,
            ),
          ],
          footer: Align(
            alignment: Alignment.centerLeft,
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => controller.text = '0000-00-00',
              child: Text(
                l10n.baota_siteEdateForever,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          submitLabel: l10n.common_save,
          onSubmit: () async {
            final value = controller.text.trim();
            if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
              showAppErrorToast(l10n.baota_siteEdateHint);
              return false;
            }
            setState(() => _busy = 'edate');
            try {
              final client = await ref.read(
                baotaClientProvider(widget.serverId).future,
              );
              await BaotaSiteExtraApi(client).setSiteEdate(
                siteId: '${widget.websiteId}',
                edate: value,
              );
              if (!mounted) return false;
              showAppSuccessToast(l10n.common_saved);
              return true;
            } catch (error) {
              if (!mounted) return false;
              showAppErrorToast(
                l10n.baota_operationFailed,
                description: '$error',
              );
              return false;
            } finally {
              if (mounted) setState(() => _busy = null);
            }
          },
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _backupNow() async {
    if (_busy != null) return;
    setState(() => _busy = 'backup');
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaSiteExtraApi(
        client,
      ).backupSite(widget.websiteId);
      if (!mounted) return;
      showAppSuccessToast(context.l10n.baota_backupNowStarted);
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

  Future<void> _pickPhpVersion() async {
    final l10n = context.l10n;
    final available = widget.settings.phpVersions.where(
      (item) =>
          item.version == widget.settings.phpVersion ||
          item.isStatic ||
          item.installed,
    );
    if (available.isEmpty) {
      showAppErrorToast(l10n.baota_siteSettingsLoadFailed);
      return;
    }
    final selected = await showCupertinoModalPopup<String>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(l10n.baota_sitePhpVersion),
        actions: [
          for (final item in available)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(sheetContext).pop(item.version),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      item.isStatic
                          ? l10n.baota_sitePhpStatic
                          : 'PHP ${item.displayVersion}',
                    ),
                  ),
                  if (item.version == widget.settings.phpVersion) ...[
                    const SizedBox(width: 6),
                    const Icon(CupertinoIcons.check_mark, size: 16),
                  ],
                ],
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(l10n.common_cancel),
        ),
      ),
    );
    if (selected == null || selected == widget.settings.phpVersion) return;
    if (!mounted) return;
    final label = selected == '00'
        ? l10n.baota_sitePhpStatic
        : 'PHP ${_displayPhp(selected)}';
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(l10n.baota_sitePhpVersion),
        content: Text(l10n.baota_sitePhpSwitchConfirm(label)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.common_cancel),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.common_confirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(
      'php',
      (api) => api.setSitePhpVersion(
        id: widget.websiteId,
        siteName: widget.siteName,
        version: selected,
      ),
    );
  }

  static String _displayPhp(String version) {
    if (RegExp(r'^\d{2}$').hasMatch(version)) {
      return '${version[0]}.${version[1]}';
    }
    return version;
  }

  Future<void> _addDocument() async {
    final controller = TextEditingController();
    String? name;
    try {
      name = await showCupertinoDialog<String>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(context.l10n.baota_siteDocumentName),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: CupertinoTextField(
              controller: controller,
              autofocus: true,
              placeholder: context.l10n.baota_siteDocumentPlaceholder,
              onSubmitted: (value) =>
                  Navigator.of(dialogContext).pop(value.trim()),
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.l10n.common_cancel),
            ),
            CupertinoDialogAction(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(context.l10n.common_confirm),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
    final value = name?.trim() ?? '';
    if (value.isEmpty || !mounted) return;
    if (value.contains(',') || value.contains('/') || value.contains('\\')) {
      showAppErrorToast(context.l10n.baota_siteDocumentInvalid);
      return;
    }
    if (_indexFiles.contains(value)) return;
    setState(() => _indexFiles = [..._indexFiles, value]);
  }

  Future<void> _saveIndex() {
    return _run(
      'index',
      (api) => api.setSiteIndex(widget.websiteId, _indexFiles),
    );
  }

  Future<void> _saveRunPath() {
    return _run(
      'runPath',
      (api) => api.setSiteRunPath(widget.websiteId, _runPath),
    );
  }

  Future<void> _saveLimit() async {
    final perServer = int.tryParse(_perServerController.text.trim()) ?? 0;
    final perIp = int.tryParse(_perIpController.text.trim()) ?? 0;
    final rate = int.tryParse(_rateController.text.trim()) ?? 0;
    if (perServer < 1 || perIp < 1 || rate < 1) {
      showAppErrorToast(context.l10n.baota_siteLimitInvalid);
      return;
    }
    await _run(
      'limit',
      (api) => api.setSiteLimitNet(
        id: widget.websiteId,
        perServer: perServer,
        perIp: perIp,
        rateKb: rate,
      ),
    );
  }

  Future<void> _disableLimit() {
    return _run('limit', (api) => api.closeSiteLimitNet(widget.websiteId));
  }

  Future<void> _togglePassword(bool enabled) async {
    if (enabled) {
      setState(() => _passwordEnabled = true);
      return;
    }
    setState(() => _passwordEnabled = false);
    final ok = await _run(
      'pwd',
      (api) =>
          api.closeSiteHasPwd(id: widget.websiteId, siteName: widget.siteName),
    );
    if (!ok && mounted) {
      setState(() => _passwordEnabled = true);
    }
  }

  Future<void> _savePassword() async {
    final l10n = context.l10n;
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.length < 3 || password.length < 3 || password.length > 8) {
      showAppErrorToast(l10n.baota_sitePasswordHint);
      return;
    }
    await _run(
      'pwd',
      (api) => api.setSiteHasPwd(
        id: widget.websiteId,
        siteName: widget.siteName,
        username: username,
        password: password,
      ),
    );
  }
}

class _SettingsActionRow extends StatelessWidget {
  const _SettingsActionRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(vertical: 10),
      minimumSize: Size.zero,
      onPressed: busy ? null : onTap,
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.secondaryLabel(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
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
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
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

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      color: AppColors.separator(context).withValues(alpha: 0.2),
    );
  }
}

class _PhpVersionCard extends StatelessWidget {
  const _PhpVersionCard({
    required this.settings,
    required this.busy,
    required this.onTap,
  });

  final BaotaSiteSettings settings;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final available = settings.phpLoaded && settings.phpVersionsLoaded;
    final current = settings.phpVersion;
    final label = !available
        ? l10n.baota_siteSectionUnavailable
        : current.isEmpty || current == '00'
        ? l10n.baota_sitePhpStatic
        : 'PHP ${_SettingsBodyState._displayPhp(current)}';
    return PanelListCard(
      onTap: busy ? null : onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: CupertinoColors.systemIndigo
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              TablerIcons.brand_php,
              size: 19,
              color: CupertinoColors.systemIndigo.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_sitePhpVersion,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            Icon(
              available ? TablerIcons.chevron_right : TablerIcons.refresh,
              size: 17,
              color: AppColors.tertiaryLabel(context),
            ),
        ],
      ),
    );
  }
}

class _SectionUnavailable extends StatelessWidget {
  const _SectionUnavailable({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onRetry,
      child: Row(
        children: [
          Icon(
            TablerIcons.alert_triangle,
            size: 15,
            color: CupertinoColors.systemOrange.resolveFrom(context),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              context.l10n.baota_siteSectionUnavailable,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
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

class _DocChip extends StatelessWidget {
  const _DocChip({required this.name, required this.onDelete});

  final String name;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 10, right: 4, top: 5, bottom: 5),
      decoration: BoxDecoration(
        color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: TextStyle(fontSize: 12, color: AppColors.label(context)),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(3),
            minimumSize: Size.zero,
            onPressed: onDelete,
            child: Icon(
              TablerIcons.x,
              size: 12,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? CupertinoColors.activeBlue.resolveFrom(context)
        : AppColors.secondaryLabel(context);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      minimumSize: Size.zero,
      borderRadius: BorderRadius.circular(9),
      color: selected
          ? color.withValues(alpha: 0.12)
          : AppColors.tertiaryBackground(context).withValues(alpha: 0.4),
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: color,
        ),
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.busy, required this.onPressed});

  final bool busy;
  final Future<void> Function()? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(vertical: 9),
        minimumSize: Size.zero,
        color: CupertinoColors.activeBlue.resolveFrom(context),
        borderRadius: BorderRadius.circular(9),
        onPressed: busy ? null : onPressed,
        child: busy
            ? const CupertinoActivityIndicator(
                radius: 8,
                color: CupertinoColors.white,
              )
            : Text(
                context.l10n.common_save,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: CupertinoColors.white,
                ),
              ),
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({required this.label, required this.controller});

  final String label;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        CupertinoTextField(
          controller: controller,
          keyboardType: TextInputType.number,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(9),
          ),
          style: TextStyle(fontSize: 13, color: AppColors.label(context)),
        ),
      ],
    );
  }
}

class _TextField extends StatelessWidget {
  const _TextField({
    required this.controller,
    required this.label,
    this.obscure = false,
  });

  final TextEditingController controller;
  final String label;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        CupertinoTextField(
          controller: controller,
          obscureText: obscure,
          autocorrect: false,
          enableSuggestions: false,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(9),
          ),
          style: TextStyle(fontSize: 13, color: AppColors.label(context)),
        ),
      ],
    );
  }
}
