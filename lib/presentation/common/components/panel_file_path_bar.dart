import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/theme/app_theme.dart';

/// 面板文件管理的统一路径栏。
///
/// 宝塔与 SSH 的目录模型不同（绝对路径 vs 相对 home），但用户看到的
/// 面包屑、返回上级和操作按钮应保持一致。调用方只负责把路径拆成
/// [segments] 并处理点击后的导航。
class PanelFilePathBar extends StatelessWidget {
  const PanelFilePathBar({
    super.key,
    required this.rootLabel,
    required this.segments,
    required this.canGoUp,
    required this.onUp,
    required this.onRoot,
    required this.onSegment,
    required this.onRefresh,
    this.onNewFolder,
    this.onCreate,
    this.upLabel = '',
    this.refreshLabel = '',
    this.newFolderLabel = '',
    this.createLabel = '',
    this.uploadLabel = '',
    this.onUpload,
    this.trailing,
    this.margin = const EdgeInsets.fromLTRB(10, 4, 10, 0),
  });

  final String rootLabel;
  final List<String> segments;
  final bool canGoUp;
  final VoidCallback onUp;
  final VoidCallback onRoot;
  final ValueChanged<int> onSegment;
  final VoidCallback onRefresh;

  /// 仅新建目录；与 [onCreate] 二选一。
  final VoidCallback? onNewFolder;

  /// 新建菜单（文件/目录）；提供时替换单独的「新建目录」按钮。
  final VoidCallback? onCreate;
  final String upLabel;
  final String refreshLabel;
  final String newFolderLabel;
  final String createLabel;
  final String uploadLabel;
  final VoidCallback? onUpload;
  final Widget? trailing;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _BarButton(
            icon: TablerIcons.arrow_up,
            enabled: canGoUp,
            onPressed: onUp,
            semanticLabel: upLabel,
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                children: [
                  _Crumb(label: rootLabel, onTap: onRoot),
                  for (var i = 0; i < segments.length; i++) ...[
                    Icon(
                      CupertinoIcons.chevron_right,
                      size: 11,
                      color: AppColors.tertiaryLabel(context),
                    ),
                    _Crumb(
                      label: segments[i],
                      onTap: () => onSegment(i),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (onCreate != null)
            _BarButton(
              icon: TablerIcons.folder_plus,
              onPressed: onCreate,
              semanticLabel: createLabel.isEmpty ? newFolderLabel : createLabel,
            )
          else if (onNewFolder != null)
            _BarButton(
              icon: TablerIcons.folder_plus,
              onPressed: onNewFolder,
              semanticLabel: newFolderLabel,
            ),
          _BarButton(
            icon: TablerIcons.cloud_upload,
            enabled: onUpload != null,
            onPressed: onUpload,
            semanticLabel: uploadLabel,
          ),
          _BarButton(
            icon: TablerIcons.refresh,
            onPressed: onRefresh,
            semanticLabel: refreshLabel,
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.onPressed,
    this.enabled = true,
    this.semanticLabel = '',
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final bool enabled;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      minimumSize: Size.zero,
      onPressed: enabled ? onPressed : null,
      child: Icon(
        icon,
        size: 18,
        color: enabled
            ? AppColors.label(context)
            : AppColors.tertiaryLabel(context),
        semanticLabel: semanticLabel,
      ),
    );
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.label(context),
        ),
      ),
    );
  }
}
