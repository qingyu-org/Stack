import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_docker_api.dart';
import '../../../../data/dto/baota/baota_docker_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';
import 'baota_compose_deploy_page.dart';
import 'baota_compose_templates_page.dart';
import 'baota_docker_app_store_page.dart';

enum _ResourceTab { images, volumes, networks, projects }

/// Docker 资源中心：镜像、数据卷、网络与 Compose 项目。
///
/// 只读列表配合少量安全操作（清理悬空资源、创建卷/网络）。删除单个镜像
/// 或卷的接口在面板文档中未公开，这里不做猜测性调用。
class BaotaDockerResourcesPage extends ConsumerStatefulWidget {
  const BaotaDockerResourcesPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaDockerResourcesPage> createState() =>
      _BaotaDockerResourcesPageState();
}

class _BaotaDockerResourcesPageState
    extends ConsumerState<BaotaDockerResourcesPage> {
  _ResourceTab _tab = _ResourceTab.images;
  bool _busy = false;

  void _invalidateCurrent() {
    switch (_tab) {
      case _ResourceTab.images:
        ref.invalidate(baotaDockerImagesProvider(widget.serverId));
      case _ResourceTab.volumes:
        ref.invalidate(baotaDockerVolumesProvider(widget.serverId));
      case _ResourceTab.networks:
        ref.invalidate(baotaDockerNetworksProvider(widget.serverId));
      case _ResourceTab.projects:
        ref.invalidate(baotaComposeProjectsProvider(widget.serverId));
    }
  }

  void _openAppStore() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaDockerAppStorePage(serverId: widget.serverId),
      ),
    );
  }

  Future<void> _refresh() async {
    _invalidateCurrent();
    try {
      switch (_tab) {
        case _ResourceTab.images:
          await ref.read(baotaDockerImagesProvider(widget.serverId).future);
        case _ResourceTab.volumes:
          await ref.read(baotaDockerVolumesProvider(widget.serverId).future);
        case _ResourceTab.networks:
          await ref.read(baotaDockerNetworksProvider(widget.serverId).future);
        case _ResourceTab.projects:
          await ref.read(baotaComposeProjectsProvider(widget.serverId).future);
      }
    } catch (_) {
      // 错误状态由列表自身展示。
    }
  }

  Future<bool> _runAction(
    Future<void> Function(BaotaDockerApi api) action,
  ) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await action(BaotaDockerApi(client));
      if (!mounted) return false;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      await _refresh();
      return true;
    } catch (error) {
      if (!mounted) return false;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openComposeDeploy() async {
    final deployed = await Navigator.of(context).push<bool>(
      CupertinoPageRoute<bool>(
        builder: (_) => BaotaComposeDeployPage(serverId: widget.serverId),
      ),
    );
    if (deployed == true && mounted) _refresh();
  }

  Future<void> _openComposeTemplates() async {
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaComposeTemplatesPage(serverId: widget.serverId),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _operateProject(
    BaotaDockerProject project,
    String operation,
  ) async {
    await _runAction(
      (api) => api.operateComposeProject(project.id, operation),
    );
  }

  Future<void> _removeProject(BaotaDockerProject project) async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.common_delete,
      content: l10n.baota_composeDeleteProjectConfirm(project.name),
      icon: TablerIcons.trash,
      destructive: true,
      confirmText: l10n.common_delete,
    );
    if (!confirmed) return;
    await _runAction((api) => api.removeComposeProject(project.id));
  }

  Future<void> _pruneImages() async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_dockerPruneImages,
      content: l10n.baota_dockerPruneImagesConfirm,
      icon: TablerIcons.trash,
      destructive: true,
      confirmText: l10n.common_confirm,
    );
    if (!confirmed) return;
    await _runAction((api) => api.pruneImages());
  }

  Future<void> _pruneNetworks() async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_dockerPruneNetworks,
      content: l10n.baota_dockerPruneNetworksConfirm,
      icon: TablerIcons.trash,
      destructive: true,
      confirmText: l10n.common_confirm,
    );
    if (!confirmed) return;
    await _runAction((api) => api.pruneNetworks());
  }

  Future<void> _createVolume() async {
    final l10n = context.l10n;
    final nameController = TextEditingController();
    final driverController = TextEditingController(text: 'local');
    try {
      final saved = await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_dockerAddVolume,
          subtitle: l10n.baota_dockerVolumeSubtitle,
          icon: TablerIcons.database,
          fields: [
            PanelFormField(
              controller: nameController,
              label: l10n.baota_dockerVolumeName,
              placeholder: 'app_data',
              autofocus: true,
            ),
            PanelFormField(
              controller: driverController,
              label: l10n.baota_dockerDriverLabel,
              placeholder: 'local',
            ),
          ],
          submitLabel: l10n.common_create,
          onSubmit: () async {
            final name = nameController.text.trim();
            if (name.isEmpty) {
              showAppErrorToast(l10n.baota_dockerVolumeName);
              return false;
            }
            return _runAction(
              (api) => api.addVolume(
                name: name,
                driver: driverController.text.trim(),
              ),
            );
          },
        ),
      );
      if (saved == true && mounted) {
        setState(() => _tab = _ResourceTab.volumes);
      }
    } finally {
      nameController.dispose();
      driverController.dispose();
    }
  }

  Future<void> _createNetwork() async {
    final l10n = context.l10n;
    final nameController = TextEditingController();
    final driverController = TextEditingController(text: 'bridge');
    try {
      final saved = await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_dockerAddNetwork,
          subtitle: l10n.baota_dockerNetworkSubtitle,
          icon: TablerIcons.network,
          fields: [
            PanelFormField(
              controller: nameController,
              label: l10n.baota_dockerNetworkName,
              placeholder: 'app_bridge',
              autofocus: true,
            ),
            PanelFormField(
              controller: driverController,
              label: l10n.baota_dockerDriverLabel,
              placeholder: 'bridge',
            ),
          ],
          submitLabel: l10n.common_create,
          onSubmit: () async {
            final name = nameController.text.trim();
            if (name.isEmpty) {
              showAppErrorToast(l10n.baota_dockerNetworkName);
              return false;
            }
            return _runAction(
              (api) => api.createNetwork(
                name: name,
                driver: driverController.text.trim(),
              ),
            );
          },
        ),
      );
      if (saved == true && mounted) {
        setState(() => _tab = _ResourceTab.networks);
      }
    } finally {
      nameController.dispose();
      driverController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_dockerResources,
      trailingBuilder: (isDark, isOverlapping) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _busy ? null : _openAppStore,
            child: const Icon(TablerIcons.shopping_cart, size: 19),
          ),
          if (_tab == _ResourceTab.volumes)
            CupertinoButton(
              padding: const EdgeInsets.all(6),
              minimumSize: Size.zero,
              onPressed: _busy ? null : _createVolume,
              child: const Icon(TablerIcons.plus, size: 20),
            ),
          if (_tab == _ResourceTab.networks)
            CupertinoButton(
              padding: const EdgeInsets.all(6),
              minimumSize: Size.zero,
              onPressed: _busy ? null : _createNetwork,
              child: const Icon(TablerIcons.plus, size: 20),
            ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _busy ? null : _refresh,
            child: const Icon(TablerIcons.refresh, size: 20),
          ),
        ],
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
            child: CupertinoSlidingSegmentedControl<int>(
              groupValue: _tab.index,
              onValueChanged: (value) {
                if (value == null) return;
                setState(() => _tab = _ResourceTab.values[value]);
              },
              children: {
                0: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  child: Text(l10n.baota_dockerTabImages),
                ),
                1: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  child: Text(l10n.baota_dockerTabVolumes),
                ),
                2: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  child: Text(l10n.baota_dockerTabNetworks),
                ),
                3: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  child: Text(l10n.baota_dockerTabProjects),
                ),
              },
            ),
          ),
          Expanded(child: _buildTab()),
        ],
      ),
    );
  }

  Widget _buildTab() {
    return switch (_tab) {
      _ResourceTab.images => _AsyncList<BaotaDockerImage>(
        provider: ref.watch(baotaDockerImagesProvider(widget.serverId)),
        onRetry: _invalidateCurrent,
        emptyIcon: TablerIcons.brand_docker,
        emptyTitle: context.l10n.baota_dockerImagesEmpty,
        header: _SectionAction(
          icon: TablerIcons.trash,
          label: context.l10n.baota_dockerPruneImages,
          color: CupertinoColors.systemRed,
          onTap: _busy ? null : _pruneImages,
        ),
        itemBuilder: (image) => _ImageCard(image: image),
      ),
      _ResourceTab.volumes => _AsyncList<BaotaDockerVolume>(
        provider: ref.watch(baotaDockerVolumesProvider(widget.serverId)),
        onRetry: _invalidateCurrent,
        emptyIcon: TablerIcons.database,
        emptyTitle: context.l10n.baota_dockerVolumesEmpty,
        itemBuilder: (volume) => _ResourceCard(
          icon: TablerIcons.database,
          title: volume.name,
          subtitle: volume.mountpoint,
          trailing: volume.driver,
        ),
      ),
      _ResourceTab.networks => _AsyncList<BaotaDockerNetwork>(
        provider: ref.watch(baotaDockerNetworksProvider(widget.serverId)),
        onRetry: _invalidateCurrent,
        emptyIcon: TablerIcons.network,
        emptyTitle: context.l10n.baota_dockerNetworksEmpty,
        header: _SectionAction(
          icon: TablerIcons.trash,
          label: context.l10n.baota_dockerPruneNetworks,
          color: CupertinoColors.systemRed,
          onTap: _busy ? null : _pruneNetworks,
        ),
        itemBuilder: (network) => _ResourceCard(
          icon: TablerIcons.network,
          title: network.name,
          subtitle: network.id,
          trailing: network.driver,
        ),
      ),
      _ResourceTab.projects => _AsyncList<BaotaDockerProject>(
        provider: ref.watch(baotaComposeProjectsProvider(widget.serverId)),
        onRetry: _invalidateCurrent,
        emptyIcon: TablerIcons.stack_2,
        emptyTitle: context.l10n.baota_dockerProjectsEmpty,
        header: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _SectionAction(
              icon: TablerIcons.file_code,
              label: context.l10n.baota_composeTemplates,
              color: CupertinoColors.systemIndigo.resolveFrom(context),
              onTap: _busy ? null : _openComposeTemplates,
            ),
            const SizedBox(width: 8),
            _SectionAction(
              icon: TablerIcons.plus,
              label: context.l10n.baota_composeNew,
              color: CupertinoColors.activeBlue.resolveFrom(context),
              onTap: _busy ? null : _openComposeDeploy,
            ),
          ],
        ),
        itemBuilder: (project) => _ComposeProjectCard(
          project: project,
          busy: _busy,
          onOperate: (operation) => _operateProject(project, operation),
          onRemove: () => _removeProject(project),
        ),
      ),
    };
  }
}

class _AsyncList<T> extends StatelessWidget {
  const _AsyncList({
    required this.provider,
    required this.onRetry,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.itemBuilder,
    this.header,
  });

  final AsyncValue<List<T>> provider;
  final VoidCallback onRetry;
  final IconData emptyIcon;
  final String emptyTitle;
  final Widget Function(T item) itemBuilder;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return provider.when(
      loading: () => const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: PanelListSkeleton(itemCount: 5, itemHeight: 74),
      ),
      error: (error, _) => BaotaErrorView(error: error, onRetry: onRetry),
      data: (items) {
        if (items.isEmpty) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (header != null) ...[header!, const SizedBox(height: 8)],
              const SizedBox(height: 32),
              AppEmptyState(icon: emptyIcon, title: emptyTitle),
            ],
          );
        }
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (header != null) ...[header!, const SizedBox(height: 4)],
            for (final item in items) itemBuilder(item),
          ],
        );
      },
    );
  }
}

class _ImageCard extends StatelessWidget {
  const _ImageCard({required this.image});

  final BaotaDockerImage image;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      child: Row(
        children: [
          Icon(
            TablerIcons.brand_docker,
            size: 20,
            color: CupertinoColors.activeBlue.resolveFrom(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  image.reference,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _formatBytes(image.sizeBytes),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(
            label: image.used
                ? l10n.baota_dockerImageUsed
                : l10n.baota_dockerImageUnused,
            active: image.used,
            inactiveColor: AppColors.secondaryLabel(context),
          ),
        ],
      ),
    );
  }
}

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return PanelListCard(
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: CupertinoColors.systemIndigo.resolveFrom(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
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
          if (trailing.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              trailing,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionAction extends StatelessWidget {
  const _SectionAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effective = onTap == null ? AppColors.tertiaryLabel(context) : color;
    return Align(
      alignment: Alignment.centerRight,
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        color: effective.withValues(alpha: 0.1),
        disabledColor: CupertinoColors.systemGrey.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        onPressed: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: effective),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: effective,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

class _ComposeProjectCard extends StatelessWidget {
  const _ComposeProjectCard({
    required this.project,
    required this.busy,
    required this.onOperate,
    required this.onRemove,
  });

  final BaotaDockerProject project;
  final bool busy;
  final ValueChanged<String> onOperate;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final running = project.isRunning;
    final color = running == true
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : running == false
        ? AppColors.secondaryLabel(context)
        : AppColors.tertiaryLabel(context);
    return PanelListCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(TablerIcons.stack_2, size: 19, color: color),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      project.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.label(context),
                      ),
                    ),
                    if (project.remark.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        project.remark,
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
              StatusPill(
                label: running == true
                    ? l10n.baota_statusRunning
                    : running == false
                    ? l10n.baota_statusStopped
                    : l10n.common_unknown,
                active: running,
                activeColor: color,
                inactiveColor: color,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ProjectAction(
                  icon: running == true
                      ? TablerIcons.player_stop
                      : TablerIcons.player_play,
                  label: running == true
                      ? l10n.containers_stop
                      : l10n.containers_start,
                  color: running == true
                      ? CupertinoColors.systemRed.resolveFrom(context)
                      : CupertinoColors.systemGreen.resolveFrom(context),
                  onTap: busy || running == null
                      ? null
                      : () => onOperate(running ? 'stop' : 'start'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ProjectAction(
                  icon: TablerIcons.refresh,
                  label: l10n.containers_restart,
                  color: CupertinoColors.activeBlue.resolveFrom(context),
                  onTap: busy ? null : () => onOperate('restart'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ProjectAction(
                  icon: TablerIcons.trash,
                  label: l10n.common_delete,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                  onTap: busy ? null : onRemove,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProjectAction extends StatelessWidget {
  const _ProjectAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effective = onTap == null ? AppColors.tertiaryLabel(context) : color;
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(vertical: 8),
      minimumSize: Size.zero,
      color: effective.withValues(alpha: 0.1),
      disabledColor: CupertinoColors.systemGrey.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(9),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 13, color: effective),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: effective,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
