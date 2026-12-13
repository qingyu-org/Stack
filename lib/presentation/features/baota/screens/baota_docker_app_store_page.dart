import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_docker_dtos.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';
import 'baota_docker_app_install_page.dart';

/// Docker 应用商店目录。
class BaotaDockerAppStorePage extends ConsumerStatefulWidget {
  const BaotaDockerAppStorePage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaDockerAppStorePage> createState() =>
      _BaotaDockerAppStorePageState();
}

class _BaotaDockerAppStorePageState
    extends ConsumerState<BaotaDockerAppStorePage> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _open(BaotaDockerApp app) async {
    final installed = await Navigator.of(context).push<bool>(
      CupertinoPageRoute<bool>(
        builder: (_) => BaotaDockerAppInstallPage(
          serverId: widget.serverId,
          app: app,
        ),
      ),
    );
    if (installed == true && mounted) {
      ref.invalidate(baotaDockerContainersProvider(widget.serverId));
      ref.invalidate(baotaComposeProjectsProvider(widget.serverId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final apps = ref.watch(baotaDockerAppsProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_dockerApps,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: () =>
            ref.invalidate(baotaDockerAppsProvider(widget.serverId)),
        child: const Icon(TablerIcons.refresh, size: 20),
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              FrostedScaffold.contentTopPadding(context) + 6,
              16,
              6,
            ),
            child: CupertinoTextField(
              controller: _searchController,
              placeholder: l10n.baota_dockerAppsSearch,
              prefix: const Padding(
                padding: EdgeInsets.only(left: 10, right: 4),
                child: Icon(
                  TablerIcons.search,
                  size: 16,
                  color: CupertinoColors.systemGrey,
                ),
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: AppColors.tertiaryBackground(
                  context,
                ).withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              onChanged: (value) => setState(() => _query = value.trim()),
            ),
          ),
          Expanded(
            child: apps.when(
              loading: () => const Padding(
                padding: EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: PanelListSkeleton(itemCount: 6, itemHeight: 80),
              ),
              error: (error, _) => BaotaErrorView(
                error: error,
                onRetry: () =>
                    ref.invalidate(baotaDockerAppsProvider(widget.serverId)),
              ),
              data: (items) {
                final filtered = _query.isEmpty
                    ? items
                    : items.where((app) {
                        final text = '${app.name} ${app.title} ${app.type}'
                            .toLowerCase();
                        return text.contains(_query.toLowerCase());
                      }).toList(growable: false);
                if (filtered.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
                    children: [
                      AppEmptyState(
                        icon: TablerIcons.shopping_cart,
                        title: l10n.baota_dockerAppsEmpty,
                      ),
                    ],
                  );
                }
                return ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final app = filtered[index];
                    return _AppCard(app: app, onTap: () => _open(app));
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AppCard extends StatelessWidget {
  const _AppCard({required this.app, required this.onTap});

  final BaotaDockerApp app;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final versions = app.versions
        .map((version) => version.major)
        .where((value) => value.isNotEmpty)
        .join(' / ');
    return PanelListCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: CupertinoColors.systemPurple
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              TablerIcons.apps,
              size: 18,
              color: CupertinoColors.systemPurple.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  app.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (app.type.isNotEmpty) app.type,
                    if (versions.isNotEmpty) versions,
                    if (app.depends.isNotEmpty)
                      l10n.baota_dockerAppDepends(app.depends.join(', ')),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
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
