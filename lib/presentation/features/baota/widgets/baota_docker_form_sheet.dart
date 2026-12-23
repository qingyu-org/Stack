import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show LinearProgressIndicator, SelectableText;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../providers/baota_providers.dart';

/// 宝塔 Docker 容器的新建 / 设置表单。
///
/// 创建接口和编辑接口字段不同，但表单只编辑 [BaotaDockerContainerConfig]；
/// 协议差异由 DTO 的 payload 方法处理。编辑容器会重建容器，所以保存前
/// 必须二次确认，并明确提示未挂载的数据会丢失。
class BaotaDockerContainerFormSheet extends ConsumerStatefulWidget {
  const BaotaDockerContainerFormSheet({
    super.key,
    required this.serverId,
    this.initial,
  });

  final int serverId;

  /// 为空表示新建；否则是编辑表单的初始值（含容器 id）。
  final BaotaDockerContainerConfig? initial;

  bool get isEditing => initial != null;

  static Future<bool?> show(
    BuildContext context, {
    required int serverId,
    BaotaDockerContainerConfig? initial,
  }) {
    return showActionSheet<bool>(
      context: context,
      useRootNavigator: true,
      expand: true,
      builder: (_) =>
          BaotaDockerContainerFormSheet(serverId: serverId, initial: initial),
    );
  }

  @override
  ConsumerState<BaotaDockerContainerFormSheet> createState() =>
      _BaotaDockerContainerFormSheetState();
}

class _BaotaDockerContainerFormSheetState
    extends ConsumerState<BaotaDockerContainerFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _image;
  late final TextEditingController _ports;
  late final TextEditingController _network;
  late final TextEditingController _ipAddress;
  late final TextEditingController _environment;
  late final TextEditingController _volumes;
  late final TextEditingController _command;
  late final TextEditingController _memory;
  late final TextEditingController _cpu;
  late final TextEditingController _remark;

  late String _restartPolicy;
  late bool _publishAllPorts;
  late bool _autoRemove;
  late bool _privileged;
  late bool _tty;
  late bool _stdinOpen;
  bool _advanced = false;
  bool _busy = false;
  String? _error;
  Timer? _progressTimer;
  int _elapsedSeconds = 0;
  final List<String> _logs = [];
  bool _showLog = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _name = TextEditingController(text: initial?.name ?? '');
    _image = TextEditingController(text: initial?.image ?? '');
    _ports = TextEditingController(text: _portLines(initial?.ports));
    _network = TextEditingController(text: initial?.network ?? 'bridge');
    _ipAddress = TextEditingController(text: initial?.ipAddress ?? '');
    _environment = TextEditingController(text: initial?.environment ?? '');
    _volumes = TextEditingController(text: initial?.volumes ?? '');
    _command = TextEditingController(text: initial?.command ?? '');
    _memory = TextEditingController(text: initial?.memoryLimit ?? '');
    _cpu = TextEditingController(
      text: (initial?.cpuQuota ?? 0) == 0 ? '' : _trimNumber(initial!.cpuQuota),
    );
    _remark = TextEditingController(text: initial?.remark ?? '');
    _restartPolicy = initial?.restartPolicy ?? 'unless-stopped';
    _publishAllPorts = initial?.publishAllPorts ?? false;
    _autoRemove = initial?.autoRemove ?? false;
    _privileged = initial?.privileged ?? false;
    _tty = initial?.tty ?? false;
    _stdinOpen = initial?.stdinOpen ?? false;
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _name.dispose();
    _image.dispose();
    _ports.dispose();
    _network.dispose();
    _ipAddress.dispose();
    _environment.dispose();
    _volumes.dispose();
    _command.dispose();
    _memory.dispose();
    _cpu.dispose();
    _remark.dispose();
    super.dispose();
  }

  String _errorDescription(Object error) {
    if (error is BaotaException) return error.message;
    if (error is AppNetworkException) return error.message;
    return '$error';
  }

  void _appendLog(String message) {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    _logs.add(
      '[${two(now.hour)}:${two(now.minute)}:${two(now.second)}] $message',
    );
    if (mounted) setState(() {});
  }

  void _startProgress({
    required String name,
    required String image,
  }) {
    final l10n = context.l10n;
    _progressTimer?.cancel();
    _elapsedSeconds = 0;
    _logs.clear();
    _showLog = false;
    _appendLog(l10n.baota_dockerLogPreparing(name, image));
    _appendLog(l10n.baota_dockerLogSubmitted);
    _progressTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsedSeconds++);
      final seconds = _elapsedSeconds;
      if (seconds == 10 ||
          seconds == 30 ||
          seconds == 60 ||
          (seconds > 60 && seconds % 60 == 0)) {
        _appendLog(l10n.baota_dockerLogStillWorking(seconds));
      }
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = context.l10n;
    final name = _name.text.trim();
    final image = _image.text.trim();
    if (name.isEmpty) {
      setState(() => _error = l10n.baota_dockerNameRequired);
      return;
    }
    if (image.isEmpty) {
      setState(() => _error = l10n.baota_dockerImageRequired);
      return;
    }
    if (widget.initial?.fromCompose == true) return;
    if (widget.initial?.hasRestrictedPortBindings == true) return;

    if (_hasPrefixedPort(_ports.text)) {
      setState(() => _error = l10n.baota_dockerPortsHint);
      return;
    }
    final parsedPorts = _parsePortLines(_ports.text);
    final cpu = double.tryParse(_cpu.text.trim()) ?? 0;
    if (cpu < 0) {
      setState(() => _error = l10n.baota_dockerCpuInvalid);
      return;
    }

    final draft = BaotaDockerContainerConfig(
      id: widget.initial?.id ?? '',
      name: name,
      image: image,
      ports: parsedPorts,
      network: _network.text.trim().isEmpty ? 'bridge' : _network.text.trim(),
      ipAddress: _ipAddress.text.trim(),
      command: _command.text.trim(),
      // 以下字段不在表单里展示，但重建容器时必须原样带回，否则保存设置会
      // 静默清掉用户原有的 entrypoint、labels 和内存预留。
      entrypoint: widget.initial?.entrypoint ?? '',
      environment: _environment.text.trim(),
      labels: widget.initial?.labels ?? '',
      volumes: _volumes.text.trim(),
      restartPolicy: _restartPolicy,
      cpuQuota: cpu,
      memoryLimit: _memory.text.trim(),
      memoryReservation: widget.initial?.memoryReservation ?? '',
      publishAllPorts: _publishAllPorts,
      autoRemove: _autoRemove,
      privileged: _privileged,
      tty: _tty,
      stdinOpen: _stdinOpen,
      remark: _remark.text.trim(),
    );
    if (widget.isEditing) {
      final confirmed = await _confirmUpdate();
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    _startProgress(
      name: name,
      image: image,
    );
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      if (widget.isEditing) {
        await repo.updateDockerContainer(draft);
      } else {
        await repo.createDockerContainer(draft);
      }
      if (!mounted) return;
      _progressTimer?.cancel();
      _progressTimer = null;
      _appendLog(
        widget.isEditing
            ? l10n.baota_dockerUpdateSuccess
            : l10n.baota_dockerCreateSuccess,
      );
      showAppSuccessToast(
        widget.isEditing
            ? l10n.baota_dockerUpdateSuccess
            : l10n.baota_dockerCreateSuccess,
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      _progressTimer?.cancel();
      _progressTimer = null;
      if (!mounted) return;
      final message = _errorDescription(error);
      _appendLog('${l10n.baota_operationFailed}: $message');
      final lower = message.toLowerCase();
      if (lower.contains('timeout') ||
          lower.contains('timed out') ||
          message.contains('超时')) {
        _appendLog(l10n.baota_dockerLogTimeoutHint);
      } else if (lower.contains('connection aborted') ||
          lower.contains('connection reset') ||
          lower.contains('broken pipe')) {
        _appendLog(l10n.baota_dockerLogConnectionAbortedHint);
      }
      setState(() {
        _error = message;
        _busy = false;
        _showLog = true;
      });
    } finally {
      _progressTimer?.cancel();
      _progressTimer = null;
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirmUpdate() {
    final l10n = context.l10n;
    return showAppConfirmSheet(
      context,
      title: l10n.baota_dockerUpdateConfirmTitle,
      content: l10n.baota_dockerUpdateConfirmBody,
      icon: TablerIcons.alert_triangle,
      confirmText: l10n.common_save,
      destructive: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editing = widget.isEditing;
    final composeLocked = widget.initial?.fromCompose == true;
    final restrictedPorts = widget.initial?.hasRestrictedPortBindings == true;

    return ActionSheetScaffold(
      isAdaptive: true,
      isFloating: true,
      maxHeightFactor: 0.92,
      panelHeader: _FormHeader(
        icon: editing ? TablerIcons.settings : TablerIcons.brand_docker,
        title: editing ? l10n.baota_dockerEditTitle : l10n.baota_dockerAddTitle,
        subtitle: editing
            ? l10n.baota_dockerEditSubtitle
            : l10n.baota_dockerAddSubtitle,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (composeLocked) ...[
            _Notice(
              icon: TablerIcons.info_circle,
              text: l10n.baota_dockerComposeNotice,
            ),
            const SizedBox(height: 12),
          ],
          if (restrictedPorts) ...[
            _Notice(
              icon: TablerIcons.shield_lock,
              text: l10n.baota_dockerPortBindIpNotice,
            ),
            const SizedBox(height: 12),
          ],
          _SectionLabel(text: l10n.baota_dockerBasicSection),
          _SheetField(
            controller: _name,
            label: l10n.baota_dockerName,
            hint: l10n.baota_dockerNameHint,
          ),
          const SizedBox(height: 10),
          _SheetField(
            controller: _image,
            label: l10n.baota_dockerImage,
            hint: l10n.baota_dockerImageHint,
          ),
          const SizedBox(height: 10),
          _SheetField(
            controller: _ports,
            label: l10n.baota_dockerPorts,
            hint: l10n.baota_dockerPortsHint,
            maxLines: 2,
          ),
          const SizedBox(height: 12),
          _SectionLabel(text: l10n.baota_dockerRuntimeSection),
          Row(
            children: [
              Expanded(
                child: _SheetField(
                  controller: _network,
                  label: l10n.baota_dockerNetwork,
                  hint: 'bridge',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SheetField(
                  controller: _ipAddress,
                  label: l10n.baota_dockerIp,
                  hint: l10n.baota_dockerIpHint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _RestartPolicyPicker(
            value: _restartPolicy,
            onChanged: (value) => setState(() => _restartPolicy = value),
          ),
          const SizedBox(height: 10),
          _SheetField(
            controller: _command,
            label: l10n.baota_dockerCommand,
            hint: l10n.baota_dockerCommandHint,
          ),
          const SizedBox(height: 12),
          _ExpansionButton(
            expanded: _advanced,
            onTap: () => setState(() => _advanced = !_advanced),
          ),
          if (_advanced) ...[
            const SizedBox(height: 10),
            _SectionLabel(text: l10n.baota_dockerStorageSection),
            _SheetField(
              controller: _volumes,
              label: l10n.baota_dockerVolumes,
              hint: l10n.baota_dockerVolumesHint,
              maxLines: 3,
            ),
            const SizedBox(height: 10),
            _SheetField(
              controller: _environment,
              label: l10n.baota_dockerEnvironment,
              hint: l10n.baota_dockerEnvironmentHint,
              maxLines: 3,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _SheetField(
                    controller: _memory,
                    label: l10n.baota_dockerMemory,
                    hint: '512MB',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SheetField(
                    controller: _cpu,
                    label: l10n.baota_dockerCpu,
                    hint: l10n.baota_dockerCpuHint,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _SwitchRow(
              title: l10n.baota_dockerPublishAll,
              value: _publishAllPorts,
              onChanged: (value) => setState(() => _publishAllPorts = value),
            ),
            _SwitchRow(
              title: l10n.baota_dockerAutoRemove,
              value: _autoRemove,
              onChanged: (value) => setState(() => _autoRemove = value),
            ),
            _SwitchRow(
              title: l10n.baota_dockerPrivileged,
              value: _privileged,
              onChanged: (value) => setState(() => _privileged = value),
            ),
            _SwitchRow(
              title: l10n.baota_dockerTty,
              value: _tty,
              onChanged: (value) => setState(() => _tty = value),
            ),
            _SwitchRow(
              title: l10n.baota_dockerStdin,
              value: _stdinOpen,
              onChanged: (value) => setState(() => _stdinOpen = value),
            ),
            // 面板的 upgrade_container 没有 new_remark 字段，编辑时展示
            // 备注只会造成“看起来能改、实际不保存”的误解。
            if (!editing) ...[
              const SizedBox(height: 6),
              _SheetField(
                controller: _remark,
                label: l10n.baota_dockerRemark,
                hint: l10n.baota_dockerRemarkHint,
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            _Notice(
              icon: TablerIcons.alert_triangle,
              text: _error!,
              color: CupertinoColors.systemRed,
            ),
          ],
          if (_busy || _logs.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ProgressCard(
              busy: _busy,
              elapsedSeconds: _elapsedSeconds,
              showLog: _showLog,
              onToggleLog: () => setState(() => _showLog = !_showLog),
              logs: List<String>.unmodifiable(_logs),
            ),
          ],
          const SizedBox(height: 14),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 11),
            minimumSize: Size.zero,
            color: CupertinoColors.activeBlue.resolveFrom(context),
            borderRadius: BorderRadius.circular(11),
            onPressed: _busy || composeLocked || restrictedPorts
                ? null
                : _submit,
            child: _busy
                ? const CupertinoActivityIndicator(
                    radius: 9,
                    color: CupertinoColors.white,
                  )
                : Text(
                    l10n.common_save,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: CupertinoColors.white,
                    ),
                  ),
          ),
          const SizedBox(height: 4),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 9),
            minimumSize: Size.zero,
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: Text(
              l10n.common_cancel,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 解析 `主机端口:容器端口[/协议]`。
  ///
  /// 面板创建接口的 `ports` 值只接受主机端口，没有绑定 IP 字段；
  /// 带 `IP:主机端口:容器端口` 的输入会在提交前被拒绝，避免把本应
  /// 只监听 127.0.0.1 的服务静默暴露到所有网卡。
  static bool _hasPrefixedPort(String text) {
    for (final raw in text.split(RegExp(r'[\n,，;；]'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.indexOf(':') != line.lastIndexOf(':')) return true;
    }
    return false;
  }

  static Map<String, String> _parsePortLines(String text) {
    final result = <String, String>{};
    for (final raw in text.split(RegExp(r'[\n,，;；]'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final containerSplit = line.lastIndexOf(':');
      if (containerSplit <= 0 || containerSplit >= line.length - 1) continue;
      final container = line.substring(containerSplit + 1).trim();
      final rest = line.substring(0, containerSplit);
      final hostSplit = rest.lastIndexOf(':');
      final host = (hostSplit >= 0 ? rest.substring(hostSplit + 1) : rest)
          .trim();
      if (host.isEmpty || container.isEmpty) continue;
      result[container] = host;
    }
    return result;
  }

  static String _portLines(Map<String, String>? ports) {
    if (ports == null || ports.isEmpty) return '';
    return ports.entries
        .map((entry) => '${entry.value}:${entry.key}')
        .join('\n');
  }

  static String _trimNumber(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }
}

class _FormHeader extends StatelessWidget {
  const _FormHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: CupertinoColors.activeBlue
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              icon,
              size: 21,
              color: CupertinoColors.activeBlue.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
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
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: AppColors.tertiaryLabel(context),
        ),
      ),
    );
  }
}

class _SheetField extends StatelessWidget {
  const _SheetField({
    required this.controller,
    required this.label,
    this.hint = '',
    this.maxLines = 1,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;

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
          placeholder: hint,
          keyboardType: keyboardType,
          minLines: maxLines > 1 ? maxLines : 1,
          maxLines: maxLines,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
          ),
          style: TextStyle(fontSize: 14, color: AppColors.label(context)),
        ),
      ],
    );
  }
}

class _RestartPolicyPicker extends StatelessWidget {
  const _RestartPolicyPicker({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = <String, String>{
      'no': l10n.baota_dockerRestartNo,
      'always': l10n.baota_dockerRestartAlways,
      'unless-stopped': l10n.baota_dockerRestartUnless,
      'on-failure': l10n.baota_dockerRestartOnFailure,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.baota_dockerRestartPolicy,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final entry in options.entries)
              _ChoiceChip(
                label: entry.value,
                selected: value == entry.key,
                onTap: () => onChanged(entry.key),
              ),
          ],
        ),
      ],
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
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
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: selected ? 0.12 : 0.06),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: color.withValues(alpha: selected ? 0.4 : 0.12),
            width: 0.6,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _ExpansionButton extends StatelessWidget {
  const _ExpansionButton({required this.expanded, required this.onTap});

  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Icon(
            expanded ? CupertinoIcons.chevron_up : CupertinoIcons.chevron_down,
            size: 13,
            color: AppColors.secondaryLabel(context),
          ),
          const SizedBox(width: 5),
          Text(
            context.l10n.baota_dockerAdvanced,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 13, color: AppColors.label(context)),
            ),
          ),
          CupertinoSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? CupertinoColors.activeOrange.resolveFrom(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: resolved.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: resolved),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 11.5, height: 1.35, color: resolved),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.busy,
    required this.elapsedSeconds,
    required this.showLog,
    required this.onToggleLog,
    required this.logs,
  });

  final bool busy;
  final int elapsedSeconds;
  final bool showLog;
  final VoidCallback onToggleLog;
  final List<String> logs;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    final secondary = AppColors.secondaryLabel(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (busy)
                const CupertinoActivityIndicator(radius: 7)
              else
                Icon(TablerIcons.file_text, size: 14, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  busy
                      ? l10n.baota_dockerInProgress
                      : l10n.baota_operationFailed,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: busy ? accent : secondary,
                  ),
                ),
              ),
              if (busy)
                Text(
                  l10n.baota_dockerProgressElapsed(elapsedSeconds),
                  style: TextStyle(fontSize: 11.5, color: secondary),
                ),
            ],
          ),
          if (busy) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                minHeight: 4,
                backgroundColor: accent.withValues(alpha: 0.16),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.baota_dockerProgressHint,
              style: TextStyle(fontSize: 11.5, height: 1.35, color: secondary),
            ),
          ],
          const SizedBox(height: 6),
          CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            onPressed: onToggleLog,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  showLog
                      ? CupertinoIcons.chevron_up
                      : CupertinoIcons.chevron_down,
                  size: 12,
                  color: accent,
                ),
                const SizedBox(width: 4),
                Text(
                  showLog
                      ? l10n.baota_dockerHideLog
                      : l10n.baota_dockerViewLog,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
          if (showLog) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.tertiaryBackground(
                  context,
                ).withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                logs.join('\n'),
                style: TextStyle(
                  fontSize: 11,
                  height: 1.45,
                  fontFamily: 'monospace',
                  color: AppColors.label(context),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
