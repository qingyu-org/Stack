import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/l10n_x.dart';
import '../../../core/theme/app_theme.dart';
import '../app_toast.dart';
import 'action_sheet_scaffold.dart';

/// 面板表单中的一个输入项。
class PanelFormField {
  const PanelFormField({
    required this.controller,
    required this.label,
    this.placeholder = '',
    this.obscure = false,
    this.keyboardType,
    this.maxLines = 1,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String placeholder;
  final bool obscure;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool autofocus;
}

/// 面板的新建/编辑表单底部弹窗。
///
/// 与站点、数据库、计划任务等页面共用同一套输入框、按钮和错误提示，
/// 避免每个模块各自实现一套弹窗样式。
class PanelFormSheet extends StatefulWidget {
  const PanelFormSheet({
    super.key,
    required this.title,
    this.subtitle = '',
    this.icon = TablerIcons.forms,
    required this.fields,
    this.footer,
    required this.submitLabel,
    required this.onSubmit,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<PanelFormField> fields;

  /// 输入框下方的附加内容，例如选择器或开关。
  final Widget? footer;
  final String submitLabel;

  /// 返回 true 表示已保存并关闭弹窗；返回 false 时保持弹窗打开。
  final Future<bool> Function() onSubmit;

  @override
  State<PanelFormSheet> createState() => _PanelFormSheetState();
}

class _PanelFormSheetState extends State<PanelFormSheet> {
  bool _busy = false;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final saved = await widget.onSubmit();
      if (!mounted || !saved) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ActionSheetScaffold(
      isAdaptive: true,
      isFloating: true,
      maxHeightFactor: 0.9,
      panelHeader: Padding(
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
                widget.icon,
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
                    widget.title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: AppColors.label(context),
                    ),
                  ),
                  if (widget.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < widget.fields.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _FormFieldInput(field: widget.fields[i]),
          ],
          if (widget.footer != null) ...[
            const SizedBox(height: 12),
            widget.footer!,
          ],
          const SizedBox(height: 16),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 11),
            minimumSize: Size.zero,
            color: CupertinoColors.activeBlue.resolveFrom(context),
            borderRadius: BorderRadius.circular(11),
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const CupertinoActivityIndicator(
                    radius: 9,
                    color: CupertinoColors.white,
                  )
                : Text(
                    widget.submitLabel,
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
}

class _FormFieldInput extends StatelessWidget {
  const _FormFieldInput({required this.field});

  final PanelFormField field;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          field.label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        CupertinoTextField(
          controller: field.controller,
          placeholder: field.placeholder,
          obscureText: field.obscure,
          keyboardType: field.keyboardType,
          minLines: field.maxLines > 1 ? field.maxLines : 1,
          maxLines: field.maxLines,
          autofocus: field.autofocus,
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
