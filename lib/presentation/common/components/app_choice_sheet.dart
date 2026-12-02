import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/l10n_x.dart';
import '../../../core/theme/app_theme.dart';
import 'action_sheet_launcher.dart';
import 'action_sheet_scaffold.dart';
import 'app_action_components.dart';

/// 一个可选项（文件操作、容器操作等）。
class AppChoiceAction<T> {
  const AppChoiceAction({
    required this.label,
    required this.value,
    this.icon = TablerIcons.point,
    this.destructive = false,
  });

  final String label;
  final T value;
  final IconData icon;
  final bool destructive;
}

/// 统一的底部操作选择面板。
///
/// 取代各页面各自使用的 `CupertinoActionSheet`：系统 ActionSheet 在部分
/// 设备上圆角/描边与应用的磨砂面板不一致，这里统一走 [ActionSheetScaffold]。
Future<T?> showAppChoiceSheet<T>(
  BuildContext context, {
  required String title,
  String subtitle = '',
  required List<AppChoiceAction<T>> actions,
}) {
  return showActionSheet<T>(
    context: context,
    builder: (sheetContext) => ActionSheetScaffold(
      isAdaptive: true,
      showHandle: false,
      isFloating: true,
      panelHeader: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.label(context),
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppActionGroup(
            children: [
              for (final action in actions)
                AppActionRow(
                  icon: action.icon,
                  iconColor: action.destructive
                      ? CupertinoColors.systemRed.resolveFrom(context)
                      : CupertinoColors.activeBlue.resolveFrom(context),
                  title: action.label,
                  subtitle: const SizedBox.shrink(),
                  isDestructive: action.destructive,
                  trailing: const SizedBox.shrink(),
                  onTap: () => Navigator.of(sheetContext).pop(action.value),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: CupertinoButton(
              color: AppColors.secondaryBackground(context),
              borderRadius: BorderRadius.circular(14),
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: Text(
                context.l10n.common_cancel,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.label(context),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
