import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_docker_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../widgets/baota_state_views.dart';

/// 编排模板管理：查看、创建、编辑和删除 docker-compose.yaml。
class BaotaComposeTemplatesPage extends ConsumerStatefulWidget {
  const BaotaComposeTemplatesPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaComposeTemplatesPage> createState() =>
      _BaotaComposeTemplatesPageState();
}

class _BaotaComposeTemplatesPageState
    extends ConsumerState<BaotaComposeTemplatesPage> {
  List<BaotaComposeTemplate> _templates = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _openEditor([BaotaComposeTemplate? template]) async {
    final saved = await Navigator.of(context).push<bool>(
      CupertinoPageRoute<bool>(
        builder: (_) => BaotaComposeTemplateEditorPage(
          serverId: widget.serverId,
          template: template,
        ),
      ),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _showActions(BaotaComposeTemplate template) async {
    final l10n = context.l10n;
    final confirmed = await showActionSheet<bool>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(template.name),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(sheetContext).pop(true),
            child: Text(l10n.baota_composeEditTemplate),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(sheetContext).pop(false),
            child: Text(l10n.baota_composeDeleteTemplate),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(l10n.common_cancel),
        ),
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      await _openEditor(template);
      return;
    }
    if (confirmed != false) return;
    final delete = await showAppConfirmSheet(
      context,
      title: l10n.baota_composeDeleteTemplate,
      content: l10n.baota_composeDeleteTemplateConfirm(template.name),
      icon: TablerIcons.trash,
      destructive: true,
      confirmText: l10n.common_delete,
    );
    if (!delete || !mounted) return;
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaDockerApi(client).removeComposeTemplate(template.id);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      _load();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_composeTemplates,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: () => _openEditor(),
        child: const Icon(TablerIcons.plus, size: 21),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: PanelListSkeleton(itemCount: 4, itemHeight: 86),
            )
          : _error != null
          ? BaotaErrorView(error: _error!, onRetry: _load)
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
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    l10n.baota_composeTemplateHint,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ),
                if (_templates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: AppEmptyState(
                      icon: TablerIcons.file_code,
                      title: l10n.baota_composeTemplatesEmpty,
                      actionLabel: l10n.baota_composeAddTemplate,
                      onAction: () => _openEditor(),
                    ),
                  )
                else
                  for (final template in _templates)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: PanelListCard(
                        margin: EdgeInsets.zero,
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _openEditor(template),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: CupertinoColors.systemIndigo
                                            .resolveFrom(context)
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        TablerIcons.file_code,
                                        size: 19,
                                        color: CupertinoColors.systemIndigo
                                            .resolveFrom(context),
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            template.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.label(context),
                                            ),
                                          ),
                                          if (template.remark.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              template.remark,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color:
                                                    AppColors.secondaryLabel(
                                                      context,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            CupertinoButton(
                              padding: const EdgeInsets.all(8),
                              minimumSize: Size.zero,
                              onPressed: () => _showActions(template),
                              child: Icon(
                                TablerIcons.dots,
                                size: 17,
                                color: AppColors.tertiaryLabel(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
    );
  }
}

/// YAML 模板编辑器。
class BaotaComposeTemplateEditorPage extends ConsumerStatefulWidget {
  const BaotaComposeTemplateEditorPage({
    super.key,
    required this.serverId,
    this.template,
  });

  final int serverId;
  final BaotaComposeTemplate? template;

  @override
  ConsumerState<BaotaComposeTemplateEditorPage> createState() =>
      _BaotaComposeTemplateEditorPageState();
}

class _BaotaComposeTemplateEditorPageState
    extends ConsumerState<BaotaComposeTemplateEditorPage> {
  final _nameController = TextEditingController();
  final _remarkController = TextEditingController();
  final _contentController = TextEditingController();
  bool _loading = false;
  bool _saving = false;
  bool _dirty = false;
  bool _loadingContent = false;
  bool _leaving = false;
  Object? _error;

  bool get _isEditing => widget.template != null;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_markDirty);
    _remarkController.addListener(_markDirty);
    _contentController.addListener(_markDirty);
    final template = widget.template;
    if (template != null) {
      _nameController.text = template.name;
      _remarkController.text = template.remark;
      _loadContent(template.id);
    }
  }

  void _markDirty() {
    if (_loadingContent || _dirty) return;
    setState(() => _dirty = true);
  }

  Future<void> _handleBack() async {
    if (_leaving) return;
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    final l10n = context.l10n;
    final discard = await showAppConfirmSheet(
      context,
      title: l10n.common_discardChangesTitle,
      content: l10n.common_unsavedChangesContent,
      icon: TablerIcons.alert_triangle,
      destructive: true,
      confirmText: l10n.common_discard,
    );
    if (!discard || !mounted) return;
    _leaving = true;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _remarkController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _loadContent(String templateId) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final content = await BaotaDockerApi(client).getComposeTemplate(
        templateId,
      );
      if (!mounted) return;
      _loadingContent = true;
      setState(() {
        _contentController.text = content;
        _loading = false;
        _dirty = false;
      });
      _loadingContent = false;
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final name = _nameController.text.trim();
    final content = _contentController.text;
    if (name.isEmpty) {
      showAppErrorToast(l10n.baota_composeTemplateName);
      return;
    }
    if (!RegExp(r'^[\w.\-]+$', unicode: true).hasMatch(name)) {
      showAppErrorToast(l10n.baota_composeNameInvalid);
      return;
    }
    if (content.trim().isEmpty) {
      showAppErrorToast(l10n.baota_composeContentEmpty);
      return;
    }
    setState(() => _saving = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final api = BaotaDockerApi(client);
      if (_isEditing) {
        await api.editComposeTemplate(
          id: widget.template!.id,
          name: name,
          data: content,
          remark: _remarkController.text.trim(),
        );
      } else {
        await api.addComposeTemplate(
          name: name,
          data: content,
          remark: _remarkController.text.trim(),
        );
      }
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      Navigator.of(context).pop(true);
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: FrostedScaffold(
        onBack: _handleBack,
        title: _isEditing
            ? l10n.baota_composeEditTemplate
            : l10n.baota_composeAddTemplate,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        minimumSize: Size.zero,
        onPressed: _saving || _loading ? null : _save,
        child: _saving
            ? const CupertinoActivityIndicator(radius: 8)
            : Text(
                l10n.common_save,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
      body: _loading
          ? const Center(child: CupertinoActivityIndicator())
          : _error != null
          ? BaotaErrorView(
              error: _error!,
              onRetry: () => _loadContent(widget.template!.id),
            )
          : Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                FrostedScaffold.contentTopPadding(context) + 6,
                16,
                18,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Field(
                    controller: _nameController,
                    label: l10n.baota_composeTemplateName,
                    placeholder: 'my-stack',
                  ),
                  const SizedBox(height: 10),
                  _Field(
                    controller: _remarkController,
                    label: l10n.baota_composeTemplateRemark,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.baota_composeTemplateContent,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF141416),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.separator(
                            context,
                          ).withValues(alpha: 0.18),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: CupertinoTextField(
                        controller: _contentController,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        placeholder: 'services:\n  app:\n    image: nginx:latest',
                        placeholderStyle: const TextStyle(
                          color: Color(0xFF636366),
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                        ),
                        style: const TextStyle(
                          color: Color(0xFFE5E5EA),
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          height: 1.55,
                        ),
                        padding: EdgeInsets.zero,
                        decoration: null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.placeholder = '',
  });

  final TextEditingController controller;
  final String label;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ),
        Expanded(
          child: CupertinoTextField(
            controller: controller,
            placeholder: placeholder,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(
                context,
              ).withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ],
    );
  }
}
