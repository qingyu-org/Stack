import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_deployment_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

/// 一键部署：把 WordPress、ThinkPHP 等软件包安装到已有站点。
class BaotaDeployPage extends ConsumerStatefulWidget {
  const BaotaDeployPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaDeployPage> createState() => _BaotaDeployPageState();
}

class _BaotaDeployPageState extends ConsumerState<BaotaDeployPage> {
  bool _deploying = false;

  Future<void> _deploy(BaotaDeployPackage pkg) async {
    final l10n = context.l10n;
    if (_deploying) return;
    try {
      final sites = await ref.read(
        baotaSitesProvider(widget.serverId).future,
      );
      if (!mounted) return;
      if (sites.isEmpty) {
        showAppErrorToast(l10n.baota_deployNoSite);
        return;
      }
      final site = await showAppChoiceSheet<String>(
        context,
        title: l10n.baota_deployChooseSite,
        subtitle: pkg.displayTitle,
        actions: [
          for (final site in sites)
            AppChoiceAction(
              label: site.name,
              value: site.name,
              icon: TablerIcons.world,
            ),
        ],
      );
      if (!mounted || site == null) return;
      final confirmed = await showAppConfirmSheet(
        context,
        title: l10n.baota_deployConfirmTitle(pkg.displayTitle),
        content: l10n.baota_deployConfirmContent(pkg.displayTitle, site),
        icon: TablerIcons.rocket,
        confirmText: l10n.baota_deployTitle,
      );
      if (!confirmed || !mounted) return;
      setState(() => _deploying = true);
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final result = await BaotaDeploymentApi(client).setup(
        packageName: pkg.name,
        siteName: site,
        projectType: pkg.projectType,
      );
      if (!mounted) return;
      ref.invalidate(baotaSitesProvider(widget.serverId));
      await showActionSheet<void>(
        context: context,
        builder: (_) => _DeployResultSheet(result: result),
      );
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
    final packages = ref.watch(baotaDeployPackagesProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_deployTitle,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: () =>
            ref.invalidate(baotaDeployPackagesProvider(widget.serverId)),
        child: const Icon(TablerIcons.refresh, size: 20),
      ),
      body: packages.when(
        loading: () => const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: PanelListSkeleton(itemCount: 6, itemHeight: 80),
        ),
        error: (error, _) => BaotaErrorView(
          error: error,
          onRetry: () =>
              ref.invalidate(baotaDeployPackagesProvider(widget.serverId)),
        ),
        data: (items) {
          if (items.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
              children: [
                AppEmptyState(
                  icon: TablerIcons.rocket,
                  title: l10n.baota_deployEmpty,
                ),
              ],
            );
          }
          return Stack(
            children: [
              ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  16,
                  FrostedScaffold.contentTopPadding(context) + 6,
                  16,
                  32,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final pkg = items[index];
                  return _PackageCard(
                    package: pkg,
                    onTap: _deploying ? null : () => _deploy(pkg),
                  );
                },
              ),
              if (_deploying)
                Positioned.fill(
                  child: ColoredBox(
                    color: CupertinoColors.systemBackground
                        .resolveFrom(context)
                        .withValues(alpha: 0.72),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CupertinoActivityIndicator(radius: 12),
                        const SizedBox(height: 12),
                        Text(
                          l10n.baota_deployProgress,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.package, required this.onTap});

  final BaotaDeployPackage package;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final meta = [
      if (package.version.isNotEmpty) package.version,
      if (package.author.isNotEmpty) package.author,
    ].join(' · ');
    return PanelListCard(
      onTap: onTap,
      child: Row(
        children: [
          Icon(
            TablerIcons.rocket,
            size: 20,
            color: CupertinoColors.systemPurple.resolveFrom(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  package.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 1,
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
          const SizedBox(width: 8),
          Text(
            package.projectType.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            TablerIcons.chevron_right,
            size: 16,
            color: AppColors.tertiaryLabel(context),
          ),
        ],
      ),
    );
  }
}

class _DeployResultSheet extends StatelessWidget {
  const _DeployResultSheet({required this.result});

  final BaotaDeployResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ActionSheetScaffold(
      isAdaptive: true,
      showHandle: false,
      isFloating: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              TablerIcons.circle_check,
              size: 48,
              color: CupertinoColors.systemGreen.resolveFrom(context),
            ),
            const SizedBox(height: 14),
            Text(
              l10n.baota_deploySuccess,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.label(context),
              ),
            ),
            if (result.successUrl.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                result.successUrl,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ],
            const SizedBox(height: 18),
            CupertinoButton.filled(
              borderRadius: BorderRadius.circular(12),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.common_gotIt),
            ),
          ],
        ),
      ),
    );
  }
}
