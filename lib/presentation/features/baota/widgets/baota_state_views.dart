import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../data/api/baota/baota_plugin_call.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/panel_list_skeleton.dart';

/// 宝塔页面统一的错误 + 重试状态。
class BaotaErrorView extends StatelessWidget {
  const BaotaErrorView({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final message = error.toString();
    final normalized = message.toLowerCase();
    // 插件未安装 / 面板不支持该接口 / 返回空响应：都属于“能力不可用”，
    // 用插件图标展示，不当成面板故障。
    final isUnsupported =
        error is BaotaPluginUnavailable ||
        normalized.contains('不支持') ||
        normalized.contains('返回空响应') ||
        normalized.contains('not support') ||
        normalized.contains('unsupported');

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
      children: [
        AppEmptyState(
          icon: isUnsupported
              ? TablerIcons.plug_off
              : TablerIcons.alert_triangle,
          title: isUnsupported
              ? context.l10n.baota_notSupported
              : context.l10n.baota_loadFailed,
          subtitle: message,
          actionLabel: context.l10n.common_retry,
          onAction: onRetry,
        ),
      ],
    );
  }
}

/// 宝塔页面统一的空状态。
class BaotaEmptyView extends StatelessWidget {
  const BaotaEmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.onRefresh,
  });

  final IconData icon;
  final String title;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final content = AppEmptyState(
      icon: icon,
      title: title,
      actionLabel: onRefresh == null ? null : context.l10n.common_refresh,
      onAction: onRefresh == null ? null : () => onRefresh!(),
    );
    if (onRefresh == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
        children: [content],
      );
    }
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: onRefresh!),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
            child: content,
          ),
        ),
      ],
    );
  }
}

/// 宝塔页面统一的加载状态。
///
/// 与 1Panel / SSH 共用同一组圆角骨架，不再使用半透明灰块 + 转圈。
class BaotaLoadingView extends StatelessWidget {
  const BaotaLoadingView({super.key, this.itemCount = 4, this.itemHeight = 78});

  final int itemCount;
  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    return PanelListSkeleton(itemCount: itemCount, itemHeight: itemHeight);
  }
}
