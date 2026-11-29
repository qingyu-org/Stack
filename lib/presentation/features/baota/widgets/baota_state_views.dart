import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../common/components/app_empty_state.dart';

/// 宝塔页面统一的错误 + 重试状态。
class BaotaErrorView extends StatelessWidget {
  const BaotaErrorView({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final message = error.toString();
    final normalized = message.toLowerCase();
    final isUnsupported =
        normalized.contains('不支持') ||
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
class BaotaLoadingView extends StatelessWidget {
  const BaotaLoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            height: i == 0 ? 96 : 64,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.secondaryBackground(
                context,
              ).withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        const SizedBox(height: 8),
        const Center(child: CupertinoActivityIndicator()),
      ],
    );
  }
}
