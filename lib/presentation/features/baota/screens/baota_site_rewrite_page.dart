import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_site_extra_api.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';

/// 宝塔站点伪静态：模板套用与自定义规则编辑。
class BaotaSiteRewritePage extends ConsumerStatefulWidget {
  const BaotaSiteRewritePage({
    super.key,
    required this.serverId,
    required this.siteName,
  });

  final int serverId;
  final String siteName;

  @override
  ConsumerState<BaotaSiteRewritePage> createState() =>
      _BaotaSiteRewritePageState();
}

class _BaotaSiteRewritePageState
    extends ConsumerState<BaotaSiteRewritePage> {
  final _editorController = TextEditingController();
  List<String> _templates = const [];
  String? _selectedTemplate;
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _editorController.dispose();
    super.dispose();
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
      final api = BaotaSiteExtraApi(client);
      final templates = await api.getRewriteTemplates(widget.siteName);
      String content = '';
      try {
        content = await api.getRewriteContent(widget.siteName);
      } catch (_) {
        // 部分面板版本把规则文件放在其他路径；读不到时仍允许套用模板。
      }
      if (!mounted) return;
      setState(() {
        _templates = templates;
        _editorController.text = content;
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

  Future<void> _applyTemplate() async {
    final template = _selectedTemplate;
    if (template == null || template.isEmpty || _saving) return;
    final confirmed = await showAppConfirmSheet(
      context,
      title: context.l10n.baota_rewriteTitle,
      content: context.l10n.baota_rewriteApplyConfirm(template),
      confirmText: context.l10n.baota_rewriteApply,
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaSiteExtraApi(client).applyRewriteTemplate(
        siteName: widget.siteName,
        template: template,
      );
    });
  }

  Future<void> _saveCustom() async {
    if (_saving) return;
    await _run(() async {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaSiteExtraApi(client).saveRewriteContent(
        siteName: widget.siteName,
        content: _editorController.text,
      );
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _saving = true);
    try {
      await action();
      if (!mounted) return;
      showAppSuccessToast(context.l10n.baota_rewriteSaved);
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_rewriteTitle,
      body: _loading
          ? const Padding(
              padding: EdgeInsets.fromLTRB(16, 24, 16, 16),
              child: PanelListSkeleton(itemCount: 4, itemHeight: 56),
            )
          : _error != null
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 48, 16, 16),
              child: AppEmptyState(
                icon: TablerIcons.alert_triangle,
                title: l10n.baota_rewriteLoadFailed,
                subtitle: '$_error',
                actionLabel: l10n.common_retry,
                onAction: _load,
              ),
            )
          : ListView(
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
                Text(
                  l10n.baota_rewriteTemplates,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
                const SizedBox(height: 8),
                PanelListCard(
                  padding: const EdgeInsets.all(14),
                  margin: EdgeInsets.zero,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final template in _templates)
                        _TemplateChip(
                          label: template,
                          selected: template == _selectedTemplate,
                          onTap: () =>
                              setState(() => _selectedTemplate = template),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                CupertinoButton.filled(
                  borderRadius: BorderRadius.circular(12),
                  onPressed:
                      _selectedTemplate == null || _saving ? null : _applyTemplate,
                  child: _saving
                      ? const CupertinoActivityIndicator(
                          radius: 9,
                          color: CupertinoColors.white,
                        )
                      : Text(l10n.baota_rewriteApply),
                ),
                const SizedBox(height: 22),
                Text(
                  l10n.baota_rewriteCustom,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
                const SizedBox(height: 8),
                PanelListCard(
                  padding: const EdgeInsets.all(12),
                  margin: EdgeInsets.zero,
                  child: CupertinoTextField(
                    controller: _editorController,
                    maxLines: 12,
                    minLines: 8,
                    style: const TextStyle(
                      fontFamily: 'Menlo',
                      fontSize: 12,
                      height: 1.5,
                    ),
                    placeholder: r'rewrite ^/old$ /new permanent;',
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.tertiaryBackground(context).withValues(
                        alpha: 0.4,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                CupertinoButton(
                  borderRadius: BorderRadius.circular(12),
                  color: CupertinoColors.activeBlue.resolveFrom(context),
                  onPressed: _saving ? null : _saveCustom,
                  child: Text(l10n.baota_rewriteSaveCustom),
                ),
              ],
            ),
    );
  }
}

class _TemplateChip extends StatelessWidget {
  const _TemplateChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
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
