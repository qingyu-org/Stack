import 'package:dio/dio.dart';
import 'package:featherstack/core/widgets/app_toggle_switch.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/server_host_normalizer.dart';
import '../../../../data/repositories_impl/server_repository_impl.dart';
import '../../../../domain/entities/panel_probe_result.dart';
import '../../../../domain/entities/panel_type.dart';
import '../../../../domain/entities/server.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/cupertino_grouped_form.dart';
import '../providers/servers_provider.dart';
import 'panel_type_picker_sheet.dart';

/// 面板默认端口：宝塔为 8888，1Panel 为 10000。
///
/// 地址里显式写了端口时优先使用；端口输入框留空时按面板类型回退，不能
/// 一律回退到 1Panel 的 10000，否则会把宝塔服务器保存/探测到错误端点。
int? _resolvePort({
  required PanelType panelType,
  required int? addressPort,
  required String portText,
}) {
  if (addressPort != null) return addressPort;
  final text = portText.trim();
  if (text.isEmpty) {
    return panelType == PanelType.baota ? 8888 : 10000;
  }
  return int.tryParse(text);
}

class AddServerSheet extends ConsumerStatefulWidget {
  const AddServerSheet({
    super.key,
    this.server,
    this.initialPanelType = PanelType.onePanel,
  });

  final Server? server;

  /// 新建时由类型选择器传入；编辑时以 [server] 上保存的类型为准。
  final PanelType initialPanelType;

  static Future<void> show(
    BuildContext context, {
    PanelType panelType = PanelType.onePanel,
  }) {
    return showActionSheet(
      context: context,
      expand: false,
      builder: (context) => AddServerSheet(initialPanelType: panelType),
    );
  }

  static Future<void> edit(BuildContext context, Server server) {
    return showActionSheet(
      context: context,
      expand: false,
      builder: (context) => AddServerSheet(server: server),
    );
  }

  @override
  ConsumerState<AddServerSheet> createState() => _AddServerSheetState();
}

class _AddServerSheetState extends ConsumerState<AddServerSheet> {
  final _nameController = TextEditingController();
  final _hostController = TextEditingController();
  final _portController = TextEditingController(text: '10000');
  final _apiKeyController = TextEditingController();
  final _nameFocusNode = FocusNode();
  final _hostFocusNode = FocusNode();
  final _portFocusNode = FocusNode();
  final _apiKeyFocusNode = FocusNode();
  final _apiKeyFieldKey = GlobalKey();
  CancelToken? _connectionCancelToken;
  bool _isHttps = false;
  bool _allowInsecureConnections = false;
  bool _obscureApiKey = true;
  bool _isLoading = false;
  bool _isApiKeyLoading = false;
  PanelEditionOverride _editionOverride = PanelEditionOverride.auto;
  late PanelType _panelType;

  bool get _isEditing => widget.server != null;

  @override
  void initState() {
    super.initState();
    _apiKeyFocusNode.addListener(_handleApiKeyFocusChange);
    final server = widget.server;
    _panelType = server?.panelType ?? widget.initialPanelType;
    if (server == null) {
      if (_panelType == PanelType.baota) {
        _portController.text = '8888';
      }
      return;
    }
    _nameController.text = server.name ?? '';
    _hostController.text = server.host;
    _portController.text = server.port.toString();
    _isHttps = server.isHttps;
    _allowInsecureConnections = server.allowInsecureConnections;
    _editionOverride = server.editionOverride;
    // 企业版档位只对宝塔开放；切换到其他面板类型时回退到自动探测，
    // 避免分段控件拿到不在选项里的 groupValue。
    if (_panelType != PanelType.baota &&
        _editionOverride == PanelEditionOverride.enterprise) {
      _editionOverride = PanelEditionOverride.auto;
    }
    _loadApiKey(server.id);
  }

  @override
  void dispose() {
    _connectionCancelToken?.cancel('Sheet disposed');
    _apiKeyFocusNode.removeListener(_handleApiKeyFocusChange);
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _apiKeyController.dispose();
    _nameFocusNode.dispose();
    _hostFocusNode.dispose();
    _portFocusNode.dispose();
    _apiKeyFocusNode.dispose();
    super.dispose();
  }

  void _cancel() {
    _connectionCancelToken?.cancel('User cancelled connection test');
    if (_isLoading) return;
    Navigator.of(context).pop();
  }

  Future<void> _loadApiKey(int serverId) async {
    setState(() => _isApiKeyLoading = true);
    try {
      final apiKey = await ref
          .read(serverRepositoryProvider)
          .getApiKey(serverId);
      if (!mounted) return;
      if (_apiKeyController.text.isEmpty) {
        _apiKeyController.text = apiKey ?? '';
      }
    } catch (error) {
      if (mounted) {
        showAppErrorToast(
          context.l10n.servers_apiKeyReadFailed,
          description: '$error',
        );
      }
    } finally {
      if (mounted) setState(() => _isApiKeyLoading = false);
    }
  }

  void _handleApiKeyFocusChange() {
    if (!_apiKeyFocusNode.hasFocus) return;
    _ensureApiKeyVisible();
    Future.delayed(const Duration(milliseconds: 320), _ensureApiKeyVisible);
  }

  void _ensureApiKeyVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final fieldContext = _apiKeyFieldKey.currentContext;
      if (fieldContext == null) return;

      Scrollable.ensureVisible(
        fieldContext,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    final address = parseServerAddressInput(_hostController.text);
    final host = address.host;
    if (host.isEmpty || (!_isEditing && _apiKeyController.text.isEmpty)) {
      final l10n = context.l10n;
      showAppErrorToast(
        _isEditing
            ? l10n.servers_hostRequired
            : l10n.servers_hostApiKeyRequired,
      );
      return;
    }

    final portText = _portController.text.trim();
    final port = _resolvePort(
      panelType: _panelType,
      addressPort: address.port,
      portText: portText,
    );
    if (address.isPortInvalid || port == null || port < 1 || port > 65535) {
      showAppErrorToast(context.l10n.servers_portInvalid);
      return;
    }

    final cancelToken = CancelToken();
    _connectionCancelToken = cancelToken;
    setState(() => _isLoading = true);
    try {
      final isHttps = address.isHttps ?? _isHttps;
      final apiKey = _apiKeyController.text;
      final shouldTestConnection = !_isEditing || apiKey.isNotEmpty;
      PanelProbeResult? probe;
      if (shouldTestConnection) {
        probe = await ref
            .read(serversNotifierProvider.notifier)
            .testConnection(
              host: host,
              port: port,
              apiKey: apiKey,
              panelType: _panelType,
              isHttps: isHttps,
              allowInsecureConnections: _allowInsecureConnections,
              cancelToken: cancelToken,
            );
      }

      if (cancelToken.isCancelled) return;

      final notifier = ref.read(serversNotifierProvider.notifier);
      if (_isEditing) {
        await notifier.updateServer(
          id: widget.server!.id,
          name: _nameController.text,
          host: host,
          port: port,
          apiKey: apiKey,
          isHttps: isHttps,
          allowInsecureConnections: _allowInsecureConnections,
          probe: probe,
          editionOverride: _editionOverride,
        );
      } else {
        await notifier.addServer(
          name: _nameController.text,
          host: host,
          port: port,
          apiKey: apiKey,
          panelType: _panelType,
          isHttps: isHttps,
          allowInsecureConnections: _allowInsecureConnections,
          probe: probe,
        );
      }

      if (mounted) {
        final l10n = context.l10n;
        showAppSuccessToast(
          _isEditing ? l10n.servers_saved : l10n.servers_added,
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (cancelToken.isCancelled) return;
      if (mounted) {
        final l10n = context.l10n;
        showAppErrorToast(
          l10n.servers_connectionFailed,
          description: l10n.servers_connectionFailedDescription('$e'),
        );
      }
    } finally {
      if (identical(_connectionCancelToken, cancelToken)) {
        _connectionCancelToken = null;
      }
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return ActionSheetScaffold(
      showHandle: false,
      isAdaptive: true,
      isFloating: true,
      hasHorizontalPadding: true,
      contentPadding: EdgeInsets.zero,
      panelHeader: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onPressed: _cancel,
                child: Text(
                  _isLoading ? l10n.servers_stop : l10n.common_cancel,
                  style: TextStyle(
                    color: _isLoading
                        ? CupertinoColors.systemRed.resolveFrom(context)
                        : AppColors.secondaryLabel(context),
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _isLoading
                        ? l10n.servers_connecting
                        : (_isEditing
                              ? l10n.servers_editPanel
                              : l10n.servers_addPanel),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _PanelTypeBadge(type: _panelType),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onPressed: _isLoading || _isApiKeyLoading ? null : _submit,
                child: _isLoading || _isApiKeyLoading
                    ? const CupertinoActivityIndicator(radius: 10)
                    : Text(
                        _isEditing ? l10n.common_save : l10n.common_create,
                        style: TextStyle(
                          color: CupertinoColors.activeBlue.resolveFrom(
                            context,
                          ),
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCupertinoSectionHeader(title: l10n.servers_connectionSettings),
          AppCupertinoGroupedBox(
            children: [
              AppCupertinoFormTile(
                label: l10n.servers_name,
                child: _buildTextField(
                  controller: _nameController,
                  placeholder: l10n.servers_namePlaceholder,
                  focusNode: _nameFocusNode,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _hostFocusNode.requestFocus(),
                ),
              ),
              AppCupertinoFormTile(
                label: l10n.servers_host,
                child: _buildTextField(
                  controller: _hostController,
                  placeholder: l10n.servers_hostPlaceholder,
                  focusNode: _hostFocusNode,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  onChanged: _handleHostTextChanged,
                  onSubmitted: (_) => _portFocusNode.requestFocus(),
                ),
              ),
              AppCupertinoFormTile(
                label: l10n.servers_port,
                child: _buildTextField(
                  controller: _portController,
                  placeholder: _panelType == PanelType.baota ? '8888' : '10000',
                  keyboardType: TextInputType.number,
                  focusNode: _portFocusNode,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(5),
                  ],
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                ),
              ),
              AppCupertinoFormTile(
                label: 'HTTPS',
                isLast: !_isHttps,
                child: _buildHttpsSwitch(),
              ),
              if (_isHttps)
                _SwitchTile(
                  title: l10n.settings_network_allowInsecureTitle,
                  subtitle: l10n.settings_network_allowInsecureSubtitle,
                  value: _allowInsecureConnections,
                  onChanged: _setAllowInsecureConnections,
                  isLast: true,
                ),
            ],
          ),

          const SizedBox(height: 24),

          AppCupertinoSectionHeader(title: l10n.servers_securityAuth),
          AppCupertinoGroupedBox(
            children: [
              AppCupertinoFormTile(
                key: _apiKeyFieldKey,
                label: 'API Key',
                isLast: true,
                child: _buildApiKeyField(),
              ),
            ],
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text(
              _panelType == PanelType.baota
                  ? l10n.servers_baotaApiKeyHint
                  : l10n.servers_apiKeyHint,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ),

          if (_isEditing) ...[
            const SizedBox(height: 24),
            AppCupertinoSectionHeader(title: l10n.serverEdition_title),
            AppCupertinoGroupedBox(children: [_buildEditionSelector()]),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: Text(
                l10n.serverEdition_hint,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: AppColors.tertiaryLabel(context),
                ),
              ),
            ),
          ],

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildEditionSelector() {
    final l10n = context.l10n;
    final isBaota = _panelType == PanelType.baota;
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AppColors.label(context),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
      child: CupertinoSlidingSegmentedControl<PanelEditionOverride>(
        groupValue: _editionOverride,
        onValueChanged: (value) {
          if (value == null) return;
          setState(() => _editionOverride = value);
        },
        children: {
          PanelEditionOverride.auto: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(l10n.serverEdition_auto, style: style),
          ),
          PanelEditionOverride.community: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              isBaota ? l10n.panel_editionBasic : l10n.serverEdition_community,
              style: style,
            ),
          ),
          PanelEditionOverride.pro: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(l10n.serverEdition_pro, style: style),
          ),
          if (isBaota)
            PanelEditionOverride.enterprise: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(l10n.panel_editionEnterprise, style: style),
            ),
        },
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String placeholder,
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    FocusNode? focusNode,
    TextInputAction? textInputAction,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return SizedBox(
      height: 44,
      child: CupertinoTextField(
        controller: controller,
        placeholder: placeholder,
        obscureText: obscureText,
        keyboardType: keyboardType,
        focusNode: focusNode,
        textInputAction: textInputAction,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        inputFormatters: inputFormatters,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(fontSize: 15, color: AppColors.label(context)),
        decoration: const BoxDecoration(),
        autocorrect: false,
        enableSuggestions: !obscureText,
      ),
    );
  }

  Widget _buildHttpsSwitch() {
    return SizedBox(
      height: 44,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          AppToggleSwitch(
            value: _isHttps,
            onChanged: (val) => setState(() {
              _isHttps = val;
              if (!val) {
                _allowInsecureConnections = false;
              }
            }),
          ),
        ],
      ),
    );
  }

  /// 粘贴完整地址时自动识别协议与端口，例如
  /// `https://[2409:8a00::1]:10000` 或 `panel.example.com:8080`。
  void _handleHostTextChanged(String value) {
    final address = parseServerAddressInput(value);
    var needsRebuild = false;

    final detectedPort = address.port;
    if (detectedPort != null) {
      final portText = detectedPort.toString();
      if (_portController.text != portText) {
        _portController.text = portText;
      }
    }

    final detectedHttps = address.isHttps;
    if (detectedHttps != null && detectedHttps != _isHttps) {
      _isHttps = detectedHttps;
      if (!_isHttps) _allowInsecureConnections = false;
      needsRebuild = true;
    }

    if (needsRebuild) setState(() {});
  }

  void _setAllowInsecureConnections(bool value) {
    if (!value) {
      setState(() => _allowInsecureConnections = false);
      return;
    }

    showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(context.l10n.settings_insecure_confirmTitle),
        content: Text(context.l10n.settings_insecure_confirmContent),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.common_cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              setState(() => _allowInsecureConnections = true);
            },
            child: Text(context.l10n.settings_insecure_enable),
          ),
        ],
      ),
    );
  }

  Widget _buildApiKeyField() {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: CupertinoTextField(
              controller: _apiKeyController,
              placeholder: _isApiKeyLoading
                  ? context.l10n.servers_reading
                  : context.l10n.servers_required,
              obscureText: _obscureApiKey,
              focusNode: _apiKeyFocusNode,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => FocusScope.of(context).unfocus(),
              onTapOutside: (_) => FocusScope.of(context).unfocus(),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(fontSize: 15, color: AppColors.label(context)),
              decoration: const BoxDecoration(),
              autocorrect: false,
              enableSuggestions: false,
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            onPressed: _isApiKeyLoading
                ? null
                : () => setState(() => _obscureApiKey = !_obscureApiKey),
            child: Icon(
              _obscureApiKey ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
              size: 20,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.isLast = false,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.label(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.25,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AppToggleSwitch(value: value, onChanged: onChanged),
            ],
          ),
        ),
        if (!isLast)
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Container(
              height: 0.5,
              color: AppColors.separator(context).withValues(alpha: 0.1),
            ),
          ),
      ],
    );
  }
}

/// 面板类型小标签，显示在弹窗标题右侧。
class _PanelTypeBadge extends StatelessWidget {
  const _PanelTypeBadge({required this.type});

  final PanelType type;

  @override
  Widget build(BuildContext context) {
    final color = type.color(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.14), width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(type.icon, size: 9.5, color: color),
          const SizedBox(width: 3),
          Text(
            type.label(context.l10n),
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              height: 1.1,
              letterSpacing: 0.1,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
