import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_docker_api.dart';
import '../../../../data/dto/baota/baota_docker_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';

class _ParamInput {
  _ParamInput(this.param)
    : controller = TextEditingController(text: param.defaultValue),
      checkboxValue =
          param.defaultValue.toLowerCase() == 'true' ||
          param.defaultValue == '1';

  final BaotaDockerAppParam param;
  final TextEditingController controller;
  bool checkboxValue;

  void dispose() => controller.dispose();
}

/// 从应用商店安装 Docker 应用。
class BaotaDockerAppInstallPage extends ConsumerStatefulWidget {
  const BaotaDockerAppInstallPage({
    super.key,
    required this.serverId,
    required this.app,
  });

  final int serverId;
  final BaotaDockerApp app;

  @override
  ConsumerState<BaotaDockerAppInstallPage> createState() =>
      _BaotaDockerAppInstallPageState();
}

class _BaotaDockerAppInstallPageState
    extends ConsumerState<BaotaDockerAppInstallPage> {
  final _serviceName = TextEditingController();
  final _cpus = TextEditingController();
  final _memory = TextEditingController();
  late final List<_ParamInput> _inputs;
  late String _major;
  late String _minor;
  bool _allowAccess = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _serviceName.text = widget.app.name;
    _inputs = [
      for (final param in [...widget.app.env, ...widget.app.fields])
        if (param.key.isNotEmpty) _ParamInput(param),
    ];
    final version = widget.app.versions.isEmpty
        ? null
        : widget.app.versions.first;
    _major = version?.major ?? '';
    _minor = version == null || version.minors.isEmpty
        ? '0'
        : version.minors.first;
  }

  @override
  void dispose() {
    _serviceName.dispose();
    _cpus.dispose();
    _memory.dispose();
    for (final input in _inputs) {
      input.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final serviceName = _serviceName.text.trim();
    if (serviceName.isEmpty) {
      showAppErrorToast(l10n.baota_dockerAppRequired);
      return;
    }
    if (_major.isEmpty) {
      showAppErrorToast(l10n.baota_dockerAppNoVersion);
      return;
    }
    final params = <String, String>{};
    var domainEmpty = true;
    for (final input in _inputs) {
      if (input.param.isCheckbox) {
        params[input.param.key] = input.checkboxValue ? '1' : '0';
        continue;
      }
      final value = input.controller.text.trim();
      if (value.isEmpty) continue;
      params[input.param.key] = value;
      if (input.param.key == 'domain') domainEmpty = false;
    }
    setState(() => _busy = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaDockerApi(client).createApp(
        appName: widget.app.name,
        serviceName: serviceName,
        majorVersion: _major,
        minorVersion: _minor,
        allowAccess: _allowAccess,
        disableDomain: domainEmpty,
        cpus: _cpus.text,
        memoryLimit: _memory.text,
        params: params,
      );
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_dockerAppInstallSuccess);
      Navigator.of(context).pop(true);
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
    final app = widget.app;
    return FrostedScaffold(
      title: app.displayTitle,
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 6,
          16,
          40,
        ),
        children: [
          _Section(
            title: l10n.baota_dockerAppVersion,
            children: [
              if (app.versions.isEmpty)
                _Hint(text: l10n.baota_dockerAppNoVersion)
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final version in app.versions)
                      _Chip(
                        label: version.major,
                        selected: version.major == _major,
                        onTap: () => setState(() {
                          _major = version.major;
                          _minor = version.minors.isEmpty
                              ? '0'
                              : version.minors.first;
                        }),
                      ),
                  ],
                ),
                ..._buildMinorChips(app),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _Section(
            title: l10n.baota_dockerBasicSection,
            children: [
              _TextField(
                controller: _serviceName,
                label: l10n.baota_dockerAppServiceName,
              ),
              const SizedBox(height: 12),
              _SwitchRow(
                label: l10n.baota_dockerAppAllowAccess,
                value: _allowAccess,
                onChanged: (value) => setState(() => _allowAccess = value),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _TextField(
                      controller: _cpus,
                      label: 'CPU',
                      placeholder: '1',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TextField(
                      controller: _memory,
                      label: l10n.baota_dockerMemory,
                      placeholder: '512',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (_inputs.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Section(
              title: l10n.baota_dockerAppParams,
              children: [
                for (var i = 0; i < _inputs.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  if (_inputs[i].param.isCheckbox)
                    _SwitchRow(
                      label: _inputs[i].param.label.isEmpty
                          ? _inputs[i].param.key
                          : _inputs[i].param.label,
                      value: _inputs[i].checkboxValue,
                      onChanged: (value) => setState(
                        () => _inputs[i].checkboxValue = value,
                      ),
                    )
                  else
                    _TextField(
                      controller: _inputs[i].controller,
                      label: _inputs[i].param.label.isEmpty
                          ? _inputs[i].param.key
                          : _inputs[i].param.label,
                      placeholder: _inputs[i].param.key,
                      keyboardType: _inputs[i].param.isPort
                          ? TextInputType.number
                          : null,
                      obscure: _inputs[i].param.isPassword,
                      maxLines: _inputs[i].param.isTextarea ? 3 : 1,
                    ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 20),
          CupertinoButton.filled(
            borderRadius: BorderRadius.circular(14),
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const CupertinoActivityIndicator(
                    radius: 9,
                    color: CupertinoColors.white,
                  )
                : Text(l10n.baota_dockerAppInstall),
          ),
          if (_busy) ...[
            const SizedBox(height: 10),
            Text(
              l10n.baota_dockerAppInstalling,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildMinorChips(BaotaDockerApp app) {
    final current = app.versions.where((version) => version.major == _major);
    if (current.isEmpty) return const [];
    final minors = current.first.minors;
    if (minors.length <= 1) return const [];
    return [
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final minor in minors)
            _Chip(
              label: minor,
              selected: minor == _minor,
              onTap: () => setState(() => _minor = minor),
            ),
        ],
      ),
    ];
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
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          margin: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }
}

class _TextField extends StatelessWidget {
  const _TextField({
    required this.controller,
    required this.label,
    this.placeholder = '',
    this.keyboardType,
    this.obscure = false,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final String placeholder;
  final TextInputType? keyboardType;
  final bool obscure;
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
          obscureText: obscure,
          maxLines: obscure ? 1 : maxLines,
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

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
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
            style: TextStyle(fontSize: 14, color: AppColors.label(context)),
          ),
        ),
        CupertinoSwitch(value: value, onChanged: onChanged),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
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

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        color: AppColors.secondaryLabel(context),
      ),
    );
  }
}
