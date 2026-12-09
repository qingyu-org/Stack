import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_site_extra_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_site_advanced_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_card.dart';
import '../providers/baota_providers.dart';

/// 站点重定向配置；与站点设置页的其他区块共用相同的卡片和弹窗样式。
class BaotaSiteRedirectSection extends ConsumerWidget {
  const BaotaSiteRedirectSection({
    super.key,
    required this.serverId,
    required this.siteName,
  });

  final int serverId;
  final String siteName;

  ({int serverId, String siteName}) get _key =>
      (serverId: serverId, siteName: siteName);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(baotaSiteRedirectsProvider(_key));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(text: l10n.baota_redirectTitle),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AdvancedSectionHeader(
                title: l10n.baota_redirectTitle,
                subtitle: l10n.baota_redirectHint,
                onAdd: () => _openForm(context, ref, null),
              ),
              const SizedBox(height: 8),
              async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Center(child: CupertinoActivityIndicator(radius: 9)),
                ),
                error: (error, _) => _UnavailableRow(
                  onRetry: () =>
                      ref.invalidate(baotaSiteRedirectsProvider(_key)),
                ),
                data: (rules) {
                  if (rules.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        l10n.baota_redirectEmpty,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < rules.length; i++) ...[
                        if (i > 0) const _RuleDivider(),
                        _RuleRow(
                          icon: TablerIcons.arrow_forward_up,
                          title: rules[i].name,
                          subtitle: '${rules[i].path} → ${rules[i].targetUrl}',
                          badge: rules[i].permanent ? '301' : '302',
                          onTap: () => _openActions(context, ref, rules[i]),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openActions(
    BuildContext context,
    WidgetRef ref,
    BaotaRedirectRule rule,
  ) async {
    final l10n = context.l10n;
    final action = await showAppChoiceSheet<String>(
      context,
      title: rule.name,
      subtitle: '${rule.path} → ${rule.targetUrl}',
      actions: [
        AppChoiceAction(
          label: l10n.common_edit,
          icon: TablerIcons.pencil,
          value: 'edit',
        ),
        AppChoiceAction(
          label: l10n.common_delete,
          icon: TablerIcons.trash,
          value: 'delete',
          destructive: true,
        ),
      ],
    );
    if (!context.mounted || action == null) return;
    if (action == 'edit') {
      await _openForm(context, ref, rule);
      return;
    }
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.common_delete,
      content: l10n.baota_redirectDeleteConfirm(rule.name),
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final api = await _api(ref);
      await api.deleteSiteRedirect(siteName: siteName, name: rule.name);
      if (!context.mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      ref.invalidate(baotaSiteRedirectsProvider(_key));
    } catch (error) {
      if (!context.mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    }
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref,
    BaotaRedirectRule? rule,
  ) async {
    final l10n = context.l10n;
    final nameController = TextEditingController(text: rule?.name ?? '');
    final targetController = TextEditingController(text: rule?.targetUrl ?? '');
    final pathController = TextEditingController(text: rule?.path ?? '/');
    final flags = _RedirectFlags()
      ..permanent = rule?.permanent ?? false
      ..keepPath = rule?.keepPath ?? true;
    try {
      final saved = await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: rule == null
              ? l10n.baota_redirectAdd
              : l10n.baota_redirectEdit,
          subtitle: siteName,
          icon: TablerIcons.arrow_forward_up,
          fields: [
            if (rule == null)
              PanelFormField(
                controller: nameController,
                label: l10n.baota_redirectName,
                placeholder: 'old-site',
                autofocus: true,
              ),
            PanelFormField(
              controller: targetController,
              label: l10n.baota_redirectTarget,
              placeholder: 'https://example.com',
              autofocus: rule != null,
            ),
            PanelFormField(
              controller: pathController,
              label: l10n.baota_redirectPath,
              placeholder: '/',
            ),
          ],
          footer: _RedirectOptions(flags: flags),
          submitLabel: l10n.common_save,
          onSubmit: () async {
            final name = rule?.name ?? nameController.text.trim();
            final target = targetController.text.trim();
            final path = pathController.text.trim();
            if (name.length < 3 ||
                name.length > 15 ||
                !_isHttpUrl(target) ||
                !path.startsWith('/')) {
              showAppErrorToast(l10n.baota_redirectInvalid);
              return false;
            }
            final api = await _api(ref);
            if (rule == null) {
              await api.createSiteRedirect(
                siteName: siteName,
                name: name,
                targetUrl: target,
                path: path,
                permanent: flags.permanent,
                keepPath: flags.keepPath,
              );
            } else {
              await api.updateSiteRedirect(
                siteName: siteName,
                name: rule.name,
                targetUrl: target,
                path: path,
                permanent: flags.permanent,
                keepPath: flags.keepPath,
              );
            }
            ref.invalidate(baotaSiteRedirectsProvider(_key));
            return true;
          },
        ),
      );
      if (saved == true && context.mounted) {
        showAppSuccessToast(l10n.baota_operationSucceeded);
      }
    } finally {
      nameController.dispose();
      targetController.dispose();
      pathController.dispose();
    }
  }

  Future<BaotaApi> _api(WidgetRef ref) async {
    final client = await ref.read(baotaClientProvider(serverId).future);
    return BaotaApi(client);
  }
}

/// 站点反向代理配置。
class BaotaSiteProxySection extends ConsumerWidget {
  const BaotaSiteProxySection({
    super.key,
    required this.serverId,
    required this.siteName,
  });

  final int serverId;
  final String siteName;

  ({int serverId, String siteName}) get _key =>
      (serverId: serverId, siteName: siteName);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(baotaSiteProxiesProvider(_key));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(text: l10n.baota_proxyTitle),
        PanelListCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AdvancedSectionHeader(
                title: l10n.baota_proxyTitle,
                subtitle: l10n.baota_proxyHint,
                onAdd: () => _openForm(context, ref, null),
              ),
              const SizedBox(height: 8),
              async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Center(child: CupertinoActivityIndicator(radius: 9)),
                ),
                error: (error, _) => _UnavailableRow(
                  onRetry: () => ref.invalidate(baotaSiteProxiesProvider(_key)),
                ),
                data: (rules) {
                  if (rules.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        l10n.baota_proxyEmpty,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < rules.length; i++) ...[
                        if (i > 0) const _RuleDivider(),
                        _RuleRow(
                          icon: TablerIcons.arrows_exchange,
                          title: rules[i].name,
                          subtitle: '${rules[i].path} → ${rules[i].targetUrl}',
                          badge: l10n.baota_proxyBadge,
                          onTap: () => _openActions(context, ref, rules[i]),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openActions(
    BuildContext context,
    WidgetRef ref,
    BaotaProxyRule rule,
  ) async {
    final l10n = context.l10n;
    final action = await showAppChoiceSheet<String>(
      context,
      title: rule.name,
      subtitle: '${rule.path} → ${rule.targetUrl}',
      actions: [
        AppChoiceAction(
          label: l10n.common_edit,
          icon: TablerIcons.pencil,
          value: 'edit',
        ),
        AppChoiceAction(
          label: l10n.common_delete,
          icon: TablerIcons.trash,
          value: 'delete',
          destructive: true,
        ),
      ],
    );
    if (!context.mounted || action == null) return;
    if (action == 'edit') {
      await _openForm(context, ref, rule);
      return;
    }
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.common_delete,
      content: l10n.baota_proxyDeleteConfirm(rule.name),
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final api = await _api(ref);
      await api.deleteSiteProxy(siteName: siteName, name: rule.name);
      if (!context.mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      ref.invalidate(baotaSiteProxiesProvider(_key));
    } catch (error) {
      if (!context.mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    }
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref,
    BaotaProxyRule? rule,
  ) async {
    final l10n = context.l10n;
    final nameController = TextEditingController(text: rule?.name ?? '');
    final pathController = TextEditingController(text: rule?.path ?? '/api');
    final targetController = TextEditingController(text: rule?.targetUrl ?? '');
    try {
      final saved = await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: rule == null ? l10n.baota_proxyAdd : l10n.baota_proxyEdit,
          subtitle: siteName,
          icon: TablerIcons.arrows_exchange,
          fields: [
            if (rule == null)
              PanelFormField(
                controller: nameController,
                label: l10n.baota_proxyName,
                placeholder: 'api-proxy',
                autofocus: true,
              ),
            PanelFormField(
              controller: pathController,
              label: l10n.baota_proxyPath,
              placeholder: '/api',
              autofocus: rule != null,
            ),
            PanelFormField(
              controller: targetController,
              label: l10n.baota_proxyTarget,
              placeholder: 'http://127.0.0.1:7001',
            ),
          ],
          submitLabel: l10n.common_save,
          onSubmit: () async {
            final name = rule?.name ?? nameController.text.trim();
            final path = pathController.text.trim();
            final target = targetController.text.trim();
            if (name.length < 3 ||
                name.length > 40 ||
                !path.startsWith('/') ||
                !_isHttpUrl(target)) {
              showAppErrorToast(l10n.baota_proxyInvalid);
              return false;
            }
            final api = await _api(ref);
            if (rule == null) {
              await api.createSiteProxy(
                siteName: siteName,
                name: name,
                path: path,
                targetUrl: target,
              );
            } else {
              await api.updateSiteProxy(
                siteName: siteName,
                name: rule.name,
                path: path,
                targetUrl: target,
              );
            }
            ref.invalidate(baotaSiteProxiesProvider(_key));
            return true;
          },
        ),
      );
      if (saved == true && context.mounted) {
        showAppSuccessToast(l10n.baota_operationSucceeded);
      }
    } finally {
      nameController.dispose();
      pathController.dispose();
      targetController.dispose();
    }
  }

  Future<BaotaApi> _api(WidgetRef ref) async {
    final client = await ref.read(baotaClientProvider(serverId).future);
    return BaotaApi(client);
  }
}

class _RedirectFlags {
  bool permanent = false;
  bool keepPath = true;
}

class _RedirectOptions extends StatefulWidget {
  const _RedirectOptions({required this.flags});

  final _RedirectFlags flags;

  @override
  State<_RedirectOptions> createState() => _RedirectOptionsState();
}

class _RedirectOptionsState extends State<_RedirectOptions> {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SwitchLine(
          label: context.l10n.baota_redirectPermanent,
          value: widget.flags.permanent,
          onChanged: (value) => setState(() => widget.flags.permanent = value),
        ),
        const SizedBox(height: 6),
        _SwitchLine(
          label: context.l10n.baota_redirectKeepPath,
          value: widget.flags.keepPath,
          onChanged: (value) => setState(() => widget.flags.keepPath = value),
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
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 13, color: AppColors.label(context)),
          ),
        ),
        CupertinoSwitch(value: value, onChanged: onChanged),
      ],
    );
  }
}

class _AdvancedSectionHeader extends StatelessWidget {
  const _AdvancedSectionHeader({
    required this.title,
    required this.onAdd,
    this.subtitle = '',
  });

  final String title;
  final String subtitle;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ],
            ],
          ),
        ),
        CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: const Size.square(36),
          onPressed: onAdd,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: CupertinoColors.activeBlue
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              TablerIcons.plus,
              size: 17,
              color: CupertinoColors.activeBlue.resolveFrom(context),
            ),
          ),
        ),
      ],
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

class _UnavailableRow extends StatelessWidget {
  const _UnavailableRow({required this.onRetry});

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

class _RuleDivider extends StatelessWidget {
  const _RuleDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      color: AppColors.separator(context).withValues(alpha: 0.18),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(vertical: 9),
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: CupertinoColors.activeBlue
                  .resolveFrom(context)
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              icon,
              size: 16,
              color: CupertinoColors.activeBlue.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 1),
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
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(
                context,
              ).withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              badge,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ),
          Icon(
            CupertinoIcons.chevron_right,
            size: 14,
            color: AppColors.tertiaryLabel(context),
          ),
        ],
      ),
    );
  }
}

bool _isHttpUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}


/// 站点级 301 重定向（域名跳转）。
class BaotaSite301Section extends ConsumerStatefulWidget {
  const BaotaSite301Section({
    super.key,
    required this.serverId,
    required this.siteName,
  });

  final int serverId;
  final String siteName;

  @override
  ConsumerState<BaotaSite301Section> createState() =>
      _BaotaSite301SectionState();
}

class _BaotaSite301SectionState extends ConsumerState<BaotaSite301Section> {
  final _sourceController = TextEditingController();
  final _targetController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _enabled = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _sourceController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  Future<BaotaSiteExtraApi> _api() async {
    final client = await ref.read(
      baotaClientProvider(widget.serverId).future,
    );
    return BaotaSiteExtraApi(client);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await (await _api()).get301Status(widget.siteName);
      if (!mounted) return;
      setState(() {
        _enabled = status.enabled;
        _sourceController.text = status.source;
        _targetController.text = status.target;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final source = _sourceController.text.trim();
    final target = _targetController.text.trim();
    if (source.isEmpty || target.isEmpty) {
      showAppErrorToast(l10n.baota_301Invalid);
      return;
    }
    setState(() => _saving = true);
    try {
      await (await _api()).set301Status(
        siteName: widget.siteName,
        source: source,
        target: target,
      );
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_301Saved);
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clear() async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_301Title,
      content: l10n.baota_301ClearConfirm,
      confirmText: l10n.baota_301Clear,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await (await _api()).clear301Status(widget.siteName);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_301Cleared);
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.baota_301Title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
              ),
              if (_saving)
                const CupertinoActivityIndicator(radius: 8)
              else
                Text(
                  _enabled ? l10n.baota_301Enabled : l10n.baota_301Disabled,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _enabled
                        ? CupertinoColors.systemGreen.resolveFrom(context)
                        : AppColors.secondaryLabel(context),
                  ),
                ),
            ],
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '$_error',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: Size.zero,
                    onPressed: _load,
                    child: Text(
                      l10n.common_retry,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            const SizedBox(height: 10),
            Text(
              l10n.baota_301Hint,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppColors.secondaryLabel(context),
              ),
            ),
            const SizedBox(height: 10),
            _TextLine(
              controller: _sourceController,
              label: l10n.baota_301Source,
              placeholder: 'http://old.example.com',
            ),
            const SizedBox(height: 8),
            _TextLine(
              controller: _targetController,
              label: l10n.baota_301Target,
              placeholder: 'http://new.example.com',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    minimumSize: Size.zero,
                    color: CupertinoColors.activeBlue.resolveFrom(context),
                    borderRadius: BorderRadius.circular(9),
                    onPressed: _saving ? null : _save,
                    child: Text(
                      l10n.common_save,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CupertinoColors.white,
                      ),
                    ),
                  ),
                ),
                if (_enabled) ...[
                  const SizedBox(width: 10),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    color: CupertinoColors.systemRed
                        .resolveFrom(context)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(9),
                    onPressed: _saving ? null : _clear,
                    child: Text(
                      l10n.baota_301Clear,
                      style: TextStyle(
                        fontSize: 12,
                        color: CupertinoColors.systemRed.resolveFrom(context),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TextLine extends StatelessWidget {
  const _TextLine({
    required this.controller,
    required this.label,
    required this.placeholder,
  });

  final TextEditingController controller;
  final String label;
  final String placeholder;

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
        const SizedBox(height: 5),
        CupertinoTextField(
          controller: controller,
          placeholder: placeholder,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(9),
          ),
        ),
      ],
    );
  }
}
