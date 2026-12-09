import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_ssl_dns_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../widgets/baota_state_views.dart';

/// ACME 证书使用的 DNS API 密钥配置。
class BaotaSslDnsPage extends ConsumerStatefulWidget {
  const BaotaSslDnsPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaSslDnsPage> createState() => _BaotaSslDnsPageState();
}

class _BaotaSslDnsPageState extends ConsumerState<BaotaSslDnsPage> {
  BaotaDnsCatalog _catalog = const BaotaDnsCatalog();
  bool _loading = true;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<BaotaSslDnsApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaSslDnsApi(client);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = await _api();
      final catalog = await api.getCatalog();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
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

  Future<void> _add() async {
    final l10n = context.l10n;
    final providers = _catalog.providers;
    if (providers.isEmpty) {
      showAppErrorToast(l10n.baota_sslDnsProviderEmpty);
      return;
    }
    final providerId = await showAppChoiceSheet<String>(
      context,
      title: l10n.baota_sslDnsProvider,
      actions: [
        for (final provider in providers)
          AppChoiceAction(
            label: provider.name.isEmpty ? provider.id : provider.name,
            value: provider.id,
            icon: TablerIcons.cloud,
          ),
      ],
    );
    if (!mounted || providerId == null) return;
    final provider = providers.firstWhere((item) => item.id == providerId);
    final template = <String, String>{
      for (final param in provider.params) param: '',
    };
    final remark = TextEditingController();
    final params = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(template),
    );
    try {
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_sslDnsAdd,
          subtitle: provider.name,
          icon: TablerIcons.cloud_upload,
          fields: [
            PanelFormField(
              controller: remark,
              label: l10n.baota_sslDnsRemark,
              placeholder: provider.name,
              autofocus: true,
            ),
            PanelFormField(
              controller: params,
              label: l10n.baota_sslDnsParams,
              maxLines: 6,
              placeholder: '{}',
            ),
          ],
          footer: provider.params.isEmpty
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l10n.baota_sslDnsParamsFor(provider.params.join('、')),
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ),
          submitLabel: l10n.common_save,
          onSubmit: () async {
            final remarkText = remark.text.trim();
            final pdata = _parseParams(params.text);
            if (remarkText.isEmpty || pdata == null) {
              showAppErrorToast(
                pdata == null
                    ? l10n.baota_sslDnsInvalidJson
                    : l10n.baota_sslDnsRequired,
              );
              return false;
            }
            setState(() => _busy = true);
            try {
              final api = await _api();
              await api.addConfig(
                dnsName: provider.id,
                ps: remarkText,
                pdata: pdata,
              );
              if (!mounted) return false;
              showAppSuccessToast(l10n.baota_operationSucceeded);
              await _load();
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
      remark.dispose();
      params.dispose();
    }
  }

  static Map<String, dynamic>? _parseParams(String text) {
    try {
      final value = jsonDecode(text.trim());
      if (value is Map<String, dynamic>) return value;
      if (value is Map) return Map<String, dynamic>.from(value);
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> _openActions(BaotaDnsConfig config) async {
    final l10n = context.l10n;
    final action = await showAppChoiceSheet<String>(
      context,
      title: config.displayName,
      subtitle: config.dnsName,
      actions: [
        AppChoiceAction(
          label: l10n.baota_sslDnsEdit,
          value: 'edit',
          icon: TablerIcons.edit,
        ),
        AppChoiceAction(
          label: l10n.baota_sslDnsDelete,
          value: 'delete',
          icon: TablerIcons.trash,
          destructive: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      await _edit(config);
    } else {
      await _delete(config);
    }
  }

  Future<void> _edit(BaotaDnsConfig config) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: config.ps);
    try {
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_sslDnsEdit,
          subtitle: config.dnsName,
          icon: TablerIcons.edit,
          fields: [
            PanelFormField(
              controller: controller,
              label: l10n.baota_sslDnsRemark,
              autofocus: true,
            ),
          ],
          submitLabel: l10n.common_save,
          onSubmit: () async {
            final remark = controller.text.trim();
            if (remark.isEmpty) {
              showAppErrorToast(l10n.baota_sslDnsRequired);
              return false;
            }
            setState(() => _busy = true);
            try {
              final api = await _api();
              await api.updateConfig(dnsId: config.id, ps: remark);
              if (!mounted) return false;
              showAppSuccessToast(l10n.baota_operationSucceeded);
              await _load();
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

  Future<void> _delete(BaotaDnsConfig config) async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_sslDnsDelete,
      content: l10n.baota_sslDnsDeleteConfirm(config.displayName),
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      final api = await _api();
      await api.deleteConfig(config.id);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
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
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_sslDnsTitle,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: _busy ? null : _add,
        child: const Icon(TablerIcons.plus, size: 20),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: PanelListSkeleton(itemCount: 4, itemHeight: 76),
            )
          : _error != null
          ? BaotaErrorView(error: _error!, onRetry: _load)
          : _catalog.configs.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
              children: [
                AppEmptyState(
                  icon: TablerIcons.cloud_off,
                  title: l10n.baota_sslDnsEmpty,
                  subtitle: l10n.baota_sslDnsSubtitle,
                  actionLabel: l10n.common_refresh,
                  onAction: _load,
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                FrostedScaffold.contentTopPadding(context) + 6,
                16,
                32,
              ),
              itemCount: _catalog.configs.length,
              itemBuilder: (context, index) {
                final config = _catalog.configs[index];
                return PanelListCard(
                  onTap: _busy ? null : () => _openActions(config),
                  child: Row(
                    children: [
                      Icon(
                        TablerIcons.cloud,
                        size: 20,
                        color: CupertinoColors.systemTeal.resolveFrom(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              config.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.label(context),
                              ),
                            ),
                            if (config.dnsName.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                config.dnsName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.secondaryLabel(context),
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
                );
              },
            ),
    );
  }
}
