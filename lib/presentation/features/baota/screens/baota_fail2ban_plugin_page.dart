import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_fail2ban_api.dart';
import '../../../../data/api/baota/baota_plugin_call.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_fail2ban_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_plugin_feature_providers.dart';
import '../widgets/baota_plugin_widgets.dart';

class _Fail2banRuleFormValue {
  const _Fail2banRuleFormValue({
    required this.mode,
    required this.enabled,
    required this.port,
    required this.maxRetry,
    required this.findTime,
    required this.banTime,
    required this.dir,
  });

  final String mode;
  final bool enabled;
  final String port;
  final int maxRetry;
  final int findTime;
  final int banTime;
  final String dir;
}

class _Fail2banSiteRuleFormValue {
  const _Fail2banSiteRuleFormValue({
    required this.site,
    required this.mode,
    required this.enabled,
    required this.port,
    required this.maxRetry,
    required this.findTime,
    required this.banTime,
    required this.dir,
  });

  final String site;
  final String mode;
  final bool enabled;
  final String port;
  final int maxRetry;
  final int findTime;
  final int banTime;
  final String dir;
}

String _defaultPortForRule(BaotaFail2banRule rule) {
  if (rule.port.trim().isNotEmpty) return rule.port;
  return BaotaFail2banModeList.defaultPortFor(rule.mode);
}

String? _normalizeFail2banPort(String text) {
  final parts = text
      .trim()
      .split(',')
      .map((item) => item.trim())
      .toList(growable: false);
  if (parts.isEmpty) return null;
  for (final part in parts) {
    final port = int.tryParse(part);
    if (port == null || port <= 0 || port > 65535) return null;
  }
  return parts.join(',');
}

int? _parsePositiveInt(TextEditingController controller) {
  final value = int.tryParse(controller.text.trim());
  return value != null && value > 0 ? value : null;
}

Future<_Fail2banRuleFormValue?> _showFail2banRuleForm(
  BuildContext context, {
  required String title,
  required bool isNew,
  required String initialMode,
  required List<BaotaFail2banMode> modes,
  required String initialPort,
  required bool initialEnabled,
  required int initialMaxRetry,
  required int initialFindTime,
  required int initialBanTime,
  bool showDir = false,
  String initialDir = '',
  required Future<void> Function(_Fail2banRuleFormValue value) onSubmit,
}) async {
  final l10n = context.l10n;
  var selectedMode = initialMode;
  var enabled = initialEnabled;
  final portController = TextEditingController(text: initialPort);
  final maxRetryController = TextEditingController(text: '$initialMaxRetry');
  final findTimeController = TextEditingController(text: '$initialFindTime');
  final banTimeController = TextEditingController(text: '$initialBanTime');
  final dirController = TextEditingController(text: initialDir);
  _Fail2banRuleFormValue? submitted;
  final saved = await showActionSheet<bool>(
    context: context,
    builder: (_) => PanelFormSheet(
      title: title,
      icon: TablerIcons.shield_check,
      fields: [
        PanelFormField(
          controller: portController,
          label: l10n.baota_fail2banPort,
          placeholder: l10n.baota_fail2banPortPlaceholder,
          keyboardType: TextInputType.number,
        ),
        PanelFormField(
          controller: maxRetryController,
          label: l10n.baota_fail2banMaxRetry,
          keyboardType: TextInputType.number,
        ),
        PanelFormField(
          controller: findTimeController,
          label: l10n.baota_fail2banFindTime,
          keyboardType: TextInputType.number,
        ),
        PanelFormField(
          controller: banTimeController,
          label: l10n.baota_fail2banBanTime,
          keyboardType: TextInputType.number,
        ),
        if (showDir)
          PanelFormField(
            controller: dirController,
            label: l10n.baota_fail2banSiteDir,
            placeholder: l10n.baota_fail2banSiteDirHint,
            maxLines: 4,
          ),
      ],
      footer: StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isNew) ...[
                Text(
                  l10n.baota_fail2banServiceLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondaryLabel(sheetContext),
                  ),
                ),
                const SizedBox(height: 6),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  minimumSize: Size.zero,
                  color: AppColors.tertiaryBackground(
                    sheetContext,
                  ).withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                  onPressed: modes.isEmpty
                      ? null
                      : () async {
                          final picked = await showCupertinoModalPopup<String>(
                            context: sheetContext,
                            builder: (pickerContext) => CupertinoActionSheet(
                              title: Text(l10n.baota_fail2banServiceLabel),
                              actions: [
                                for (final mode in modes)
                                  CupertinoActionSheetAction(
                                    onPressed: () =>
                                        Navigator.of(pickerContext).pop(
                                          mode.service,
                                        ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Flexible(child: Text(mode.service)),
                                        if (mode.service == selectedMode) ...[
                                          const SizedBox(width: 6),
                                          const Icon(
                                            CupertinoIcons.check_mark,
                                            size: 16,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                              cancelButton: CupertinoActionSheetAction(
                                onPressed: () =>
                                    Navigator.of(pickerContext).pop(),
                                child: Text(l10n.common_cancel),
                              ),
                            ),
                          );
                          if (picked == null ||
                              picked == selectedMode ||
                              !sheetContext.mounted) {
                            return;
                          }
                          final pickedMode = modes.firstWhere(
                            (mode) => mode.service == picked,
                            orElse: () => modes.first,
                          );
                          setSheetState(() {
                            selectedMode = picked;
                            portController.text =
                                pickedMode.port.trim().isNotEmpty
                                ? pickedMode.port
                                : BaotaFail2banModeList.defaultPortFor(
                                    picked,
                                  );
                          });
                        },
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          selectedMode,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.label(sheetContext),
                          ),
                        ),
                      ),
                      Icon(
                        TablerIcons.chevron_down,
                        size: 16,
                        color: AppColors.secondaryLabel(sheetContext),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.baota_fail2banEnableRule,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.label(sheetContext),
                      ),
                    ),
                  ),
                  CupertinoSwitch(
                    value: enabled,
                    onChanged: (value) {
                      setSheetState(() => enabled = value);
                    },
                  ),
                ],
              ),
            ],
          );
        },
      ),
      submitLabel: isNew ? l10n.baota_pluginAdd : l10n.common_save,
      onSubmit: () async {
        final port = _normalizeFail2banPort(portController.text);
        if (port == null) {
          throw ApiBusinessException(400, l10n.baota_fail2banPortInvalid);
        }
        final maxRetry = _parsePositiveInt(maxRetryController);
        final findTime = _parsePositiveInt(findTimeController);
        final banTime = _parsePositiveInt(banTimeController);
        if (maxRetry == null || findTime == null || banTime == null) {
          throw ApiBusinessException(400, l10n.baota_fail2banPositiveInt);
        }
        final dir = dirController.text.trim();
        if (showDir && dir.isEmpty) {
          throw ApiBusinessException(400, l10n.baota_fail2banSiteDirRequired);
        }
        final value = _Fail2banRuleFormValue(
          mode: selectedMode,
          enabled: enabled,
          port: port,
          maxRetry: maxRetry,
          findTime: findTime,
          banTime: banTime,
          dir: dir,
        );
        await onSubmit(value);
        submitted = value;
        return true;
      },
    ),
  );
  portController.dispose();
  maxRetryController.dispose();
  findTimeController.dispose();
  banTimeController.dispose();
  dirController.dispose();
  return saved == true ? submitted : null;
}

Future<_Fail2banSiteRuleFormValue?> _showFail2banSiteRuleForm(
  BuildContext context, {
  required List<String> sites,
  required Set<String> existingModes,
  required Future<void> Function(_Fail2banSiteRuleFormValue value) onSubmit,
}) async {
  final l10n = context.l10n;
  var selectedSite = sites.first;
  var selectedMode = 'site-cc';
  for (final site in sites) {
    if (!existingModes.contains('$site-cc')) {
      selectedSite = site;
      selectedMode = 'site-cc';
      break;
    }
    if (!existingModes.contains('$site-scan')) {
      selectedSite = site;
      selectedMode = 'site-scan';
      break;
    }
  }
  var enabled = true;
  final portController = TextEditingController(text: '80,443');
  final maxRetryController = TextEditingController(text: '30');
  final findTimeController = TextEditingController(text: '300');
  final banTimeController = TextEditingController(text: '600');
  final dirController = TextEditingController();
  _Fail2banSiteRuleFormValue? submitted;
  final saved = await showActionSheet<bool>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (sheetContext, setSheetState) {
        return PanelFormSheet(
          title: l10n.baota_fail2banAddSiteRule,
          icon: TablerIcons.world,
          fields: [
            PanelFormField(
              controller: portController,
              label: l10n.baota_fail2banPort,
              placeholder: l10n.baota_fail2banPortPlaceholder,
              keyboardType: TextInputType.number,
            ),
            PanelFormField(
              controller: maxRetryController,
              label: l10n.baota_fail2banMaxRetry,
              keyboardType: TextInputType.number,
            ),
            PanelFormField(
              controller: findTimeController,
              label: l10n.baota_fail2banFindTime,
              keyboardType: TextInputType.number,
            ),
            PanelFormField(
              controller: banTimeController,
              label: l10n.baota_fail2banBanTime,
              keyboardType: TextInputType.number,
            ),
            if (selectedMode == 'site-scan')
              PanelFormField(
                controller: dirController,
                label: l10n.baota_fail2banSiteDir,
                placeholder: l10n.baota_fail2banSiteDirHint,
                maxLines: 4,
              ),
          ],
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.baota_fail2banSiteLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(sheetContext),
                ),
              ),
              const SizedBox(height: 6),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                minimumSize: Size.zero,
                color: AppColors.tertiaryBackground(
                  sheetContext,
                ).withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
                onPressed: () async {
                  final picked = await showCupertinoModalPopup<String>(
                    context: sheetContext,
                    builder: (pickerContext) => CupertinoActionSheet(
                      title: Text(l10n.baota_fail2banSiteLabel),
                      actions: [
                        for (final site in sites)
                          CupertinoActionSheetAction(
                            onPressed: () =>
                                Navigator.of(pickerContext).pop(site),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(child: Text(site)),
                                if (site == selectedSite) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    CupertinoIcons.check_mark,
                                    size: 16,
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                      cancelButton: CupertinoActionSheetAction(
                        onPressed: () => Navigator.of(pickerContext).pop(),
                        child: Text(l10n.common_cancel),
                      ),
                    ),
                  );
                  if (picked == null ||
                      picked == selectedSite ||
                      !sheetContext.mounted) {
                    return;
                  }
                  setSheetState(() => selectedSite = picked);
                },
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selectedSite,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.label(sheetContext),
                        ),
                      ),
                    ),
                    if (sites.length > 1)
                      Icon(
                        TablerIcons.chevron_down,
                        size: 16,
                        color: AppColors.secondaryLabel(sheetContext),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.baota_fail2banSiteModeLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(sheetContext),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: CupertinoSlidingSegmentedControl<String>(
                  groupValue: selectedMode,
                  children: {
                    'site-cc': Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(l10n.baota_fail2banSiteCc),
                    ),
                    'site-scan': Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(l10n.baota_fail2banSiteScan),
                    ),
                  },
                  onValueChanged: (value) {
                    if (value == null || value == selectedMode) return;
                    setSheetState(() => selectedMode = value);
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.baota_fail2banEnableRule,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.label(sheetContext),
                      ),
                    ),
                  ),
                  CupertinoSwitch(
                    value: enabled,
                    onChanged: (value) {
                      setSheetState(() => enabled = value);
                    },
                  ),
                ],
              ),
            ],
          ),
          submitLabel: l10n.baota_pluginAdd,
          onSubmit: () async {
            final port = _normalizeFail2banPort(portController.text);
            if (port == null) {
              throw ApiBusinessException(400, l10n.baota_fail2banPortInvalid);
            }
            final maxRetry = _parsePositiveInt(maxRetryController);
            final findTime = _parsePositiveInt(findTimeController);
            final banTime = _parsePositiveInt(banTimeController);
            if (maxRetry == null || findTime == null || banTime == null) {
              throw ApiBusinessException(400, l10n.baota_fail2banPositiveInt);
            }
            final isScan = selectedMode.contains('scan');
            final suffix = isScan ? 'scan' : 'cc';
            if (existingModes.contains('$selectedSite-$suffix')) {
              throw ApiBusinessException(
                400,
                l10n.baota_fail2banSiteRuleExists,
              );
            }
            final dir = dirController.text.trim();
            if (isScan && dir.isEmpty) {
              throw ApiBusinessException(
                400,
                l10n.baota_fail2banSiteDirRequired,
              );
            }
            final value = _Fail2banSiteRuleFormValue(
              site: selectedSite,
              mode: selectedMode,
              enabled: enabled,
              port: port,
              maxRetry: maxRetry,
              findTime: findTime,
              banTime: banTime,
              dir: isScan ? dir : '',
            );
            await onSubmit(value);
            submitted = value;
            return true;
          },
        );
      },
    ),
  );
  portController.dispose();
  maxRetryController.dispose();
  findTimeController.dispose();
  banTimeController.dispose();
  dirController.dispose();
  return saved == true ? submitted : null;
}

/// 宝塔 Fail2ban Manager（`fail2ban` 插件）页面。
class BaotaFail2banPluginPage extends ConsumerStatefulWidget {
  const BaotaFail2banPluginPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaFail2banPluginPage> createState() =>
      _BaotaFail2banPluginPageState();
}

class _BaotaFail2banPluginPageState
    extends ConsumerState<BaotaFail2banPluginPage> {
  String? _busy;

  Future<BaotaFail2banApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaFail2banApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(baotaFail2banStateProvider(widget.serverId));
  }

  Future<void> _run(
    String busyKey,
    Future<void> Function(BaotaFail2banApi api) action,
  ) async {
    if (_busy != null) return;
    setState(() => _busy = busyKey);
    try {
      await action(await _api());
      if (!mounted) return;
      _refresh();
      showAppSuccessToast(context.l10n.common_saved);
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

  Future<void> _editIpList({
    required String title,
    required List<String> initial,
    required Future<void> Function(BaotaFail2banApi api, List<String> ips) submit,
  }) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: initial.join('\n'));
    final saved = await showActionSheet<bool>(
      context: context,
      builder: (_) => PanelFormSheet(
        title: title,
        icon: TablerIcons.list,
        fields: [
          PanelFormField(
            controller: controller,
            label: l10n.baota_fail2banIpListHint,
            placeholder: l10n.baota_fail2banIpListHint,
            maxLines: 8,
            autofocus: true,
          ),
        ],
        submitLabel: l10n.common_save,
        onSubmit: () async {
          final ips = controller.text
              .split(RegExp(r'[\n,]'))
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty)
              .toList(growable: false);
          final api = await _api();
          await submit(api, ips);
          return true;
        },
      ),
    );
    controller.dispose();
    if (saved == true && mounted) {
      _refresh();
      showAppSuccessToast(l10n.common_saved);
    }
  }

  void _openRule(BaotaFail2banRule rule) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaFail2banRulePage(
          serverId: widget.serverId,
          rule: rule,
        ),
      ),
    );
  }

  Future<void> _addRule(BaotaFail2banState state) async {
    if (_busy != null) return;
    final l10n = context.l10n;
    setState(() => _busy = 'modes');
    BaotaFail2banModeList modeList;
    try {
      modeList = await (await _api()).getModeList();
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = null);
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
      return;
    }
    if (!mounted) return;
    setState(() => _busy = null);
    final existing = {
      for (final rule in state.antiInfo.server) rule.mode,
    };
    final available = modeList.server
        .where((mode) => !existing.contains(mode.service))
        .toList(growable: false);
    if (available.isEmpty) {
      showAppErrorToast(
        l10n.baota_fail2banAddRule,
        description: l10n.baota_fail2banAllModesAdded,
      );
      return;
    }
    final first = available.first;
    final initialPort = first.port.trim().isNotEmpty
        ? first.port
        : BaotaFail2banModeList.defaultPortFor(first.service);
    final value = await _showFail2banRuleForm(
      context,
      title: l10n.baota_fail2banAddRule,
      isNew: true,
      initialMode: first.service,
      modes: available,
      initialPort: initialPort,
      initialEnabled: true,
      initialMaxRetry: 5,
      initialFindTime: 600,
      initialBanTime: 3600,
      onSubmit: (value) async {
        await (await _api()).saveRule(
          mode: value.mode,
          enabled: value.enabled,
          port: value.port,
          maxRetry: value.maxRetry,
          findTime: value.findTime,
          banTime: value.banTime,
          isNew: true,
        );
      },
    );
    if (value == null || !mounted) return;
    _refresh();
    showAppSuccessToast(l10n.common_saved);
  }

  Future<void> _addSiteRule(BaotaFail2banState state) async {
    if (_busy != null) return;
    final l10n = context.l10n;
    setState(() => _busy = 'siteModes');
    List<String> sites;
    try {
      sites = await (await _api()).getSiteNames();
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = null);
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
      return;
    }
    if (!mounted) return;
    setState(() => _busy = null);
    if (sites.isEmpty) {
      showAppErrorToast(
        l10n.baota_fail2banAddSiteRule,
        description: l10n.baota_fail2banNoSites,
      );
      return;
    }
    final existing = {
      for (final rule in state.antiInfo.site) rule.mode,
    };
    final hasAvailable = sites.any(
      (site) =>
          !existing.contains('$site-cc') ||
          !existing.contains('$site-scan'),
    );
    if (!hasAvailable) {
      showAppErrorToast(
        l10n.baota_fail2banAddSiteRule,
        description: l10n.baota_fail2banAllSitesAdded,
      );
      return;
    }
    final value = await _showFail2banSiteRuleForm(
      context,
      sites: sites,
      existingModes: existing,
      onSubmit: (value) async {
        await (await _api()).addSiteRule(
          site: value.site,
          mode: value.mode,
          enabled: value.enabled,
          port: value.port,
          maxRetry: value.maxRetry,
          findTime: value.findTime,
          banTime: value.banTime,
          dir: value.dir,
        );
      },
    );
    if (value == null || !mounted) return;
    _refresh();
    showAppSuccessToast(l10n.common_saved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaFail2banStateProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_fail2banTitle,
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
                itemCount: 4,
                itemHeight: 84,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: error is BaotaPluginUnavailable
                        ? TablerIcons.plug_off
                        : TablerIcons.ban,
                    // 插件不可用是可诊断状态：标题给出结论，副标题保留原始
                    // 原因（方法名/空响应），方便判断是没装还是接口漂移。
                    title: error is BaotaPluginUnavailable
                        ? '${l10n.baota_pluginUnavailable}'
                              '（${l10n.baota_pluginNotInstalled}）'
                        : l10n.baota_loadFailed,
                    subtitle: error is BaotaPluginUnavailable
                        ? '${l10n.baota_pluginFail2banTitle} · '
                              '${l10n.baota_pluginFail2banSubtitle}'
                        : '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (state) {
                return SliverList.list(
                  children: [
                    _ServiceCard(
                      running: state.running,
                      busy: _busy == 'service',
                      reloading: _busy == 'reload',
                      onToggle: _busy == null
                          ? (value) => _run(
                              'service',
                              (api) => api.setRunning(value),
                            )
                          : null,
                      onReload: _busy == null
                          ? () => _run('reload', (api) => api.reload())
                          : null,
                    ),
                    BaotaPluginSectionTitle(
                      text: l10n.baota_fail2banServerRules,
                    ),
                    if (state.antiInfo.server.isEmpty)
                      PanelListCard(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            l10n.baota_fail2banNoRules,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.secondaryLabel(context),
                            ),
                          ),
                        ),
                      )
                    else
                      for (final rule in state.antiInfo.server)
                        _RuleCard(
                          rule: rule,
                          busy: _busy == 'rule:${rule.mode}',
                          enabled: _busy == null,
                          onToggle: (value) => _run(
                            'rule:${rule.mode}',
                            (api) => api.setRuleEnabled(rule, value),
                          ),
                          onOpen: () => _openRule(rule),
                        ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: BaotaPluginActionButton(
                        label: l10n.baota_fail2banAddRule,
                        icon: TablerIcons.plus,
                        filled: true,
                        loading: _busy == 'modes',
                        onTap: _busy == null ? () => _addRule(state) : null,
                      ),
                    ),
                    BaotaPluginSectionTitle(
                      text: l10n.baota_fail2banSiteRules,
                    ),
                    if (state.antiInfo.site.isEmpty)
                      PanelListCard(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            l10n.baota_fail2banNoRules,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.secondaryLabel(context),
                            ),
                          ),
                        ),
                      )
                    else
                      for (final rule in state.antiInfo.site)
                        _RuleCard(
                          rule: rule,
                          busy: _busy == 'rule:${rule.mode}',
                          enabled: _busy == null,
                          onToggle: (value) => _run(
                            'rule:${rule.mode}',
                            (api) => api.setRuleEnabled(rule, value),
                          ),
                          onOpen: () => _openRule(rule),
                        ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: BaotaPluginActionButton(
                        label: l10n.baota_fail2banAddSiteRule,
                        icon: TablerIcons.plus,
                        filled: true,
                        loading: _busy == 'siteModes',
                        onTap: _busy == null
                            ? () => _addSiteRule(state)
                            : null,
                      ),
                    ),
                    BaotaPluginSectionTitle(
                      text: l10n.baota_fail2banWhitelist,
                    ),
                    _IpListCard(
                      ips: state.whiteIps,
                      actionLabel: l10n.common_edit,
                      onEdit: _busy == null
                          ? () => _editIpList(
                              title: l10n.baota_fail2banWhitelist,
                              initial: state.whiteIps,
                              submit: (api, ips) => api.setWhiteIps(ips),
                            )
                          : null,
                    ),
                    BaotaPluginSectionTitle(
                      text: l10n.baota_fail2banBlacklist,
                    ),
                    _IpListCard(
                      ips: state.blackIps,
                      actionLabel: l10n.common_edit,
                      onEdit: _busy == null
                          ? () => _editIpList(
                              title: l10n.baota_fail2banBlacklist,
                              initial: state.blackIps,
                              submit: (api, ips) => api.setBlackIps(ips),
                            )
                          : null,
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
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.running,
    required this.busy,
    required this.reloading,
    required this.onToggle,
    required this.onReload,
  });

  final bool running;
  final bool busy;
  final bool reloading;
  final ValueChanged<bool>? onToggle;
  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: CupertinoColors.systemRed
                      .resolveFrom(context)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  TablerIcons.ban,
                  size: 19,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.baota_fail2banService,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.label(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      running
                          ? l10n.baota_statusRunning
                          : l10n.baota_statusStopped,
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
                CupertinoSwitch(value: running, onChanged: onToggle),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: BaotaPluginActionButton(
              label: l10n.baota_fail2banReload,
              icon: TablerIcons.refresh,
              loading: reloading,
              onTap: onReload,
            ),
          ),
        ],
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.rule,
    required this.busy,
    required this.enabled,
    required this.onToggle,
    required this.onOpen,
  });

  final BaotaFail2banRule rule;
  final bool busy;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final details = <String>[
      if (rule.port.isNotEmpty) 'port ${rule.port}',
      'maxretry ${rule.maxRetry}',
      'findtime ${rule.findTime}s',
      'bantime ${rule.banTime}s',
    ].join(' · ');
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      onTap: onOpen,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        rule.mode,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: rule.enabled
                          ? l10n.baota_wafOn
                          : l10n.baota_wafOff,
                      active: rule.enabled,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  details,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            CupertinoSwitch(
              value: rule.enabled,
              onChanged: enabled ? onToggle : null,
            ),
          Icon(
            TablerIcons.chevron_right,
            size: 17,
            color: AppColors.tertiaryLabel(context),
          ),
        ],
      ),
    );
  }
}

class _IpListCard extends StatelessWidget {
  const _IpListCard({
    required this.ips,
    required this.actionLabel,
    required this.onEdit,
  });

  final List<String> ips;
  final String actionLabel;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ips.isEmpty
                ? Text(
                    l10n.baota_fail2banEmptyList,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryLabel(context),
                    ),
                  )
                : Text(
                    ips.join('\n'),
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.label(context),
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          BaotaPluginActionButton(
            label: actionLabel,
            icon: TablerIcons.edit,
            onTap: onEdit,
          ),
        ],
      ),
    );
  }
}

/// Fail2ban 单条规则详情：封锁统计与当前封锁 IP 解封。
class BaotaFail2banRulePage extends ConsumerStatefulWidget {
  const BaotaFail2banRulePage({
    super.key,
    required this.serverId,
    required this.rule,
  });

  final int serverId;
  final BaotaFail2banRule rule;

  @override
  ConsumerState<BaotaFail2banRulePage> createState() =>
      _BaotaFail2banRulePageState();
}

class _BaotaFail2banRulePageState
    extends ConsumerState<BaotaFail2banRulePage> {
  String? _busy;
  late BaotaFail2banRule _rule;

  @override
  void initState() {
    super.initState();
    _rule = widget.rule;
  }

  Future<BaotaFail2banApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaFail2banApi(BaotaApi(client));
  }

  void _refresh() {
    ref.invalidate(
      baotaFail2banRuleStatusProvider((
        serverId: widget.serverId,
        mode: _rule.mode,
      )),
    );
  }

  Future<void> _unban(String ip) async {
    if (_busy != null) return;
    setState(() => _busy = 'unban:$ip');
    try {
      await (await _api()).unbanIp(_rule.mode, ip);
      if (!mounted) return;
      _refresh();
      showAppSuccessToast(context.l10n.common_saved);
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

  Future<void> _deleteRule() async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_fail2banDeleteRule,
      content: l10n.baota_fail2banDeleteConfirm,
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = 'delete');
    try {
      await (await _api()).deleteRule(_rule.mode);
      if (!mounted) return;
      ref.invalidate(baotaFail2banStateProvider(widget.serverId));
      showAppSuccessToast(l10n.common_saved);
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        l10n.baota_operationFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _editRule() async {
    final l10n = context.l10n;
    final isSiteScan = _rule.mode.endsWith('-scan');
    final value = await _showFail2banRuleForm(
      context,
      title: l10n.baota_fail2banEditRule,
      isNew: false,
      initialMode: _rule.mode,
      modes: const [],
      initialPort: _defaultPortForRule(_rule),
      initialEnabled: _rule.enabled,
      initialMaxRetry: _rule.maxRetry > 0 ? _rule.maxRetry : 5,
      initialFindTime: _rule.findTime > 0 ? _rule.findTime : 600,
      initialBanTime: _rule.banTime > 0 ? _rule.banTime : 3600,
      showDir: isSiteScan,
      initialDir: _rule.dir,
      onSubmit: (value) async {
        await (await _api()).saveRule(
          mode: _rule.mode,
          enabled: value.enabled,
          port: value.port,
          maxRetry: value.maxRetry,
          findTime: value.findTime,
          banTime: value.banTime,
          dir: isSiteScan ? value.dir : _rule.dir,
          zoneId: _rule.zoneId,
          cdnProvide: _rule.cdnProvide,
        );
      },
    );
    if (value == null || !mounted) return;
    setState(() {
      _rule = BaotaFail2banRule(
        mode: _rule.mode,
        enabled: value.enabled,
        maxRetry: value.maxRetry,
        findTime: value.findTime,
        banTime: value.banTime,
        port: value.port,
        dir: isSiteScan ? value.dir : _rule.dir,
        cdnProvide: _rule.cdnProvide,
        zoneId: _rule.zoneId,
        isSite: _rule.isSite,
      );
    });
    ref.invalidate(baotaFail2banStateProvider(widget.serverId));
    _refresh();
    showAppSuccessToast(l10n.common_saved);
  }

  Widget _buildActions(BuildContext context) {
    final l10n = context.l10n;
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          BaotaPluginActionButton(
            label: l10n.baota_fail2banEditRule,
            icon: TablerIcons.edit,
            onTap: _busy == null ? _editRule : null,
          ),
          BaotaPluginActionButton(
            label: l10n.baota_fail2banDeleteRule,
            icon: TablerIcons.trash,
            destructive: true,
            loading: _busy == 'delete',
            onTap: _busy == null ? _deleteRule : null,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(
      baotaFail2banRuleStatusProvider((
        serverId: widget.serverId,
        mode: _rule.mode,
      )),
    );
    return FrostedScaffold(
      title: _rule.mode,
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
                async.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: CupertinoActivityIndicator()),
                  ),
                  error: (error, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppEmptyState(
                        icon: TablerIcons.ban,
                        title: l10n.baota_loadFailed,
                        subtitle: '$error',
                        actionLabel: l10n.common_retry,
                        onAction: _refresh,
                      ),
                      const SizedBox(height: 16),
                      _buildActions(context),
                    ],
                  ),
                  data: (status) {
                    if (!status.available) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppEmptyState(
                            icon: TablerIcons.ban,
                            title: l10n.baota_fail2banRuleOff,
                            subtitle: status.message.isEmpty
                                ? null
                                : status.message,
                            actionLabel: l10n.common_retry,
                            onAction: _refresh,
                          ),
                          const SizedBox(height: 16),
                          _buildActions(context),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BaotaPluginMetricGrid(
                          metrics: [
                            BaotaPluginMetric(
                              l10n.baota_fail2banCurrentlyFailed,
                              '${status.currentlyFailed}',
                            ),
                            BaotaPluginMetric(
                              l10n.baota_fail2banTotalFailed,
                              '${status.totalFailed}',
                            ),
                            BaotaPluginMetric(
                              l10n.baota_fail2banCurrentlyBanned,
                              '${status.currentlyBanned}',
                            ),
                            BaotaPluginMetric(
                              l10n.baota_fail2banTotalBanned,
                              '${status.totalBanned}',
                            ),
                          ],
                        ),
                        BaotaPluginSectionTitle(
                          text: l10n.baota_fail2banBannedIps,
                        ),
                        if (status.bannedIps.isEmpty)
                          PanelListCard(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Text(
                                l10n.baota_fail2banNoBanned,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.secondaryLabel(context),
                                ),
                              ),
                            ),
                          )
                        else
                          for (final ip in status.bannedIps)
                            PanelListCard(
                              padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      ip,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.label(context),
                                      ),
                                    ),
                                  ),
                                  BaotaPluginActionButton(
                                    label: l10n.baota_syssafeUnblock,
                                    loading: _busy == 'unban:$ip',
                                    onTap: _busy == null
                                        ? () => _unban(ip)
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                        const SizedBox(height: 16),
                        _buildActions(context),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
