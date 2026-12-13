import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_docker_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';
import 'baota_compose_templates_page.dart';

/// 新建 Compose 编排项目：选择模板、命名并异步部署。
class BaotaComposeDeployPage extends ConsumerStatefulWidget {
  const BaotaComposeDeployPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaComposeDeployPage> createState() =>
      _BaotaComposeDeployPageState();
}

class _BaotaComposeDeployPageState
    extends ConsumerState<BaotaComposeDeployPage> {
  final _nameController = TextEditingController();
  final _remarkController = TextEditingController();
  List<BaotaComposeTemplate> _templates = const [];
  BaotaComposeTemplate? _selected;
  String _preview = '';
  bool _loading = true;
  bool _previewLoading = false;
  bool _deploying = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadTemplates();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final templates = await BaotaDockerApi(client).listComposeTemplates();
      if (!mounted) return;
      setState(() {
        _templates = templates;
        _loading = false;
      });
      if (templates.length == 1) _select(templates.first);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _select(BaotaComposeTemplate template) async {
    setState(() {
      _selected = template;
      _preview = '';
      _previewLoading = true;
      if (_nameController.text.trim().isEmpty) {
        _nameController.text = template.name;
      }
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final content = await BaotaDockerApi(client).getComposeTemplate(
        template.id,
      );
      if (!mounted || _selected?.id != template.id) return;
      setState(() {
        _preview = content;
        _previewLoading = false;
      });
    } catch (error) {
      if (!mounted || _selected?.id != template.id) return;
      setState(() {
        _previewLoading = false;
        _preview = '$error';
      });
    }
  }

  Future<void> _openTemplates() async {
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaComposeTemplatesPage(serverId: widget.serverId),
      ),
    );
    if (!mounted) return;
    _loadTemplates();
  }

  Future<void> _deploy() async {
    final l10n = context.l10n;
    final template = _selected;
    if (template == null) {
      showAppErrorToast(l10n.baota_composeSelectTemplate);
      return;
    }
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showAppErrorToast(l10n.baota_composeProjectName);
      return;
    }
    if (!RegExp(r'^[\w.\-]+$', unicode: true).hasMatch(name)) {
      showAppErrorToast(l10n.baota_composeNameInvalid);
      return;
    }
    setState(() => _deploying = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final task = await BaotaDockerApi(client).createComposeProject(
        templateId: template.id,
        projectName: name,
        remark: _remarkController.text.trim(),
      );
      if (!mounted) return;
      final deployed = await Navigator.of(context).push<bool>(
        CupertinoPageRoute<bool>(
          builder: (_) => BaotaComposeTaskPage(
            serverId: widget.serverId,
            task: task,
            projectName: name,
          ),
        ),
      );
      if (deployed == true && mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _deploying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_composeNew,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: _openTemplates,
        child: const Icon(TablerIcons.file_code, size: 20),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: PanelListSkeleton(itemCount: 3, itemHeight: 96),
            )
          : _error != null
          ? BaotaErrorView(error: _error!, onRetry: _loadTemplates)
          : _templates.isEmpty
          ? Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                FrostedScaffold.contentTopPadding(context) + 80,
                16,
                48,
              ),
              child: AppEmptyState(
                icon: TablerIcons.file_code,
                title: l10n.baota_composeNoTemplates,
                actionLabel: l10n.baota_composeAddTemplate,
                onAction: _openTemplates,
              ),
            )
          : ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                FrostedScaffold.contentTopPadding(context) + 6,
                16,
                36,
              ),
              children: [
                _SectionLabel(text: l10n.baota_composeSelectTemplate),
                for (final template in _templates)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _TemplateOption(
                      template: template,
                      selected: template.id == _selected?.id,
                      onTap: () => _select(template),
                    ),
                  ),
                const SizedBox(height: 12),
                _SectionLabel(text: l10n.baota_composeProjectInfo),
                PanelListCard(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    children: [
                      _LabeledField(
                        controller: _nameController,
                        label: l10n.baota_composeProjectName,
                        placeholder: 'my-stack',
                      ),
                      const SizedBox(height: 12),
                      _LabeledField(
                        controller: _remarkController,
                        label: l10n.baota_composeProjectRemark,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _SectionLabel(text: l10n.baota_composePreview),
                    const Spacer(),
                    if (_selected != null)
                      Text(
                        _selected!.name,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ),
                  ],
                ),
                Container(
                  height: 180,
                  decoration: BoxDecoration(
                    color: const Color(0xFF141416),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  clipBehavior: Clip.antiAlias,
                  child: _previewLoading
                      ? const Center(
                          child: CupertinoActivityIndicator(
                            color: CupertinoColors.systemGrey,
                          ),
                        )
                      : _preview.trim().isEmpty
                      ? Center(
                          child: Text(
                            l10n.baota_composeSelectTemplate,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF8E8E93),
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Text(
                            _preview.trimRight(),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              height: 1.5,
                              color: Color(0xFFE5E5EA),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 10),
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
                        l10n.baota_composeDeployNote,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.tertiaryLabel(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                CupertinoButton.filled(
                  borderRadius: BorderRadius.circular(14),
                  onPressed: _deploying ? null : _deploy,
                  child: _deploying
                      ? const CupertinoActivityIndicator(
                          radius: 9,
                          color: CupertinoColors.white,
                        )
                      : Text(l10n.baota_composeDeploy),
                ),
              ],
            ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.controller,
    required this.label,
    this.placeholder = '',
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
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        CupertinoTextField(
          controller: controller,
          placeholder: placeholder,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          textInputAction: placeholder.isEmpty
              ? TextInputAction.done
              : TextInputAction.next,
          decoration: BoxDecoration(
            color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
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
      padding: const EdgeInsets.only(left: 4, bottom: 7),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.secondaryLabel(context),
        ),
      ),
    );
  }
}

class _TemplateOption extends StatelessWidget {
  const _TemplateOption({
    required this.template,
    required this.selected,
    required this.onTap,
  });

  final BaotaComposeTemplate template;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.1)
              : AppColors.tertiaryBackground(context).withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.55)
                : AppColors.separator(context).withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? TablerIcons.circle_check_filled
                  : TablerIcons.circle,
              size: 18,
              color: selected ? accent : AppColors.tertiaryLabel(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    template.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                  if (template.remark.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      template.remark,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 异步部署进度页：轮询任务日志，结束后可直接关闭。
class BaotaComposeTaskPage extends ConsumerStatefulWidget {
  const BaotaComposeTaskPage({
    super.key,
    required this.serverId,
    required this.task,
    required this.projectName,
    this.pollInterval = const Duration(milliseconds: 1500),
  });

  final int serverId;
  final BaotaComposeTask task;
  final String projectName;

  /// 轮询间隔；测试可缩短以验证失败提示。
  final Duration pollInterval;

  @override
  ConsumerState<BaotaComposeTaskPage> createState() =>
      _BaotaComposeTaskPageState();
}

class _BaotaComposeTaskPageState extends ConsumerState<BaotaComposeTaskPage> {
  final _scrollController = ScrollController();
  Timer? _timer;
  BaotaComposeTaskLog? _state;
  bool _polling = false;
  bool _pinnedToBottom = true;
  Object? _pollError;
  int _pollFailures = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (!_scrollController.hasClients) return;
      final position = _scrollController.position;
      _pinnedToBottom =
          position.pixels >= position.maxScrollExtent - 40;
    });
    _poll();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(widget.pollInterval, (_) => _poll());
  }

  void _retryPolling() {
    if (!mounted) return;
    setState(() {
      _pollError = null;
      _pollFailures = 0;
    });
    _startTimer();
    _poll();
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final state = await BaotaDockerApi(
        client,
      ).getComposeTaskLogs(widget.task.taskId);
      if (!mounted) return;
      setState(() {
        _state = state;
        _pollError = null;
        _pollFailures = 0;
      });
      _scrollToBottom();
      if (state.isFinished) {
        _timer?.cancel();
        ref.invalidate(baotaComposeProjectsProvider(widget.serverId));
      }
    } catch (error) {
      // 部署任务启动初期日志文件可能尚未建立，先容忍少量失败；持续失败
      // 时停止轮询并给出重试入口，避免页面永远停在“部署中”。
      _pollFailures++;
      if (_pollFailures >= 3 && mounted) {
        _timer?.cancel();
        setState(() => _pollError = error);
      }
    } finally {
      _polling = false;
    }
  }

  void _scrollToBottom() {
    if (!_pinnedToBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = _state;
    final finished = state?.isFinished == true;
    final failed = state?.isFailed == true;
    final success = state?.isSuccess == true;
    final statusColor = failed
        ? CupertinoColors.systemRed.resolveFrom(context)
        : success
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : CupertinoColors.activeBlue.resolveFrom(context);
    return FrostedScaffold(
      title: l10n.baota_composeTaskLogs,
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 6,
          16,
          20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelListCard(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: finished
                        ? Icon(
                            failed
                                ? TablerIcons.alert_triangle
                                : TablerIcons.check,
                            size: 21,
                            color: statusColor,
                          )
                        : CupertinoActivityIndicator(
                            radius: 9,
                            color: statusColor,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.projectName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.label(context),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          success
                              ? l10n.baota_composeDeploySuccess
                              : failed
                              ? l10n.baota_composeDeployFailed
                              : _pollError != null
                              ? l10n.baota_composeStateUnknown
                              : l10n.baota_composeDeploying,
                          style: TextStyle(
                            fontSize: 12,
                            color: _pollError != null
                                ? CupertinoColors.systemOrange.resolveFrom(
                                    context,
                                  )
                                : statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!finished)
                    Text(
                      widget.task.taskId,
                      style: TextStyle(
                        fontSize: 10,
                        color: AppColors.tertiaryLabel(context),
                        fontFamily: 'monospace',
                      ),
                    ),
                ],
              ),
            ),
            if (failed && (state?.errorMessage.isNotEmpty ?? false)) ...[
              const SizedBox(height: 8),
              Text(
                state!.errorMessage,
                style: TextStyle(
                  fontSize: 11.5,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              ),
            ],
            if (_pollError != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
                decoration: BoxDecoration(
                  color: CupertinoColors.systemOrange
                      .resolveFrom(context)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    Icon(
                      TablerIcons.wifi_off,
                      size: 16,
                      color: CupertinoColors.systemOrange.resolveFrom(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.baota_composePollFailed,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      onPressed: _retryPolling,
                      child: Text(
                        l10n.common_retry,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF141416),
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(),
                  child: Text(
                    (state?.logs.trimRight().isNotEmpty ?? false)
                        ? state!.logs.trimRight()
                        : l10n.baota_composeDeploying,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      height: 1.5,
                      color: Color(0xFFE5E5EA),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            CupertinoButton.filled(
              borderRadius: BorderRadius.circular(14),
              onPressed: () => Navigator.of(context).pop(success),
              child: Text(
                finished
                    ? l10n.baota_composeClose
                    : l10n.baota_composeRunInBackground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
