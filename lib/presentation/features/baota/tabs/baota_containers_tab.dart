import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/panel_container_card.dart';
import '../providers/baota_providers.dart';
import '../screens/baota_docker_detail_page.dart';
import '../screens/baota_docker_resources_page.dart';
import '../widgets/baota_docker_form_sheet.dart';
import '../widgets/baota_state_views.dart';

class BaotaContainersTab extends ConsumerStatefulWidget {
  const BaotaContainersTab({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaContainersTab> createState() => _BaotaContainersTabState();
}

class _BaotaContainersTabState extends ConsumerState<BaotaContainersTab> {
  final Set<String> _busy = {};

  Future<void> _refresh() async {
    ref.invalidate(baotaDockerContainersProvider(widget.serverId));
    await ref.read(baotaDockerContainersProvider(widget.serverId).future);
  }

  Future<void> _operate(
    BaotaDockerContainer container,
    String operation,
  ) async {
    final l10n = context.l10n;
    final key = container.id.isNotEmpty ? container.id : container.name;
    setState(() => _busy.add(key));
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      await repo.operateDockerContainer(container, operation);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      ref.invalidate(baotaDockerContainersProvider(widget.serverId));
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  void _openDetail(BaotaDockerContainer container) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaDockerDetailPage(
          serverId: widget.serverId,
          container: container,
        ),
      ),
    );
  }

  void _openResources() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaDockerResourcesPage(serverId: widget.serverId),
      ),
    );
  }

  Future<void> _addContainer() async {
    final created = await BaotaDockerContainerFormSheet.show(
      context,
      serverId: widget.serverId,
    );
    if (created == true && mounted) {
      ref.invalidate(baotaDockerContainersProvider(widget.serverId));
    }
  }

  Future<void> _openSettings(BaotaDockerContainer container) async {
    final l10n = context.l10n;
    final key = container.id.isNotEmpty ? container.id : container.name;
    setState(() => _busy.add(key));
    try {
      final repo = await ref.read(
        baotaRepositoryProvider(widget.serverId).future,
      );
      final config = await repo.getDockerContainerConfig(key);
      if (!mounted) return;
      final updated = await BaotaDockerContainerFormSheet.show(
        context,
        serverId: widget.serverId,
        initial: config,
      );
      if (updated == true && mounted) {
        ref.invalidate(baotaDockerContainersProvider(widget.serverId));
      }
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final containers = ref.watch(
      baotaDockerContainersProvider(widget.serverId),
    );
    return containers.when(
      loading: () => const BaotaLoadingView(),
      error: (error, _) => BaotaErrorView(
        error: error,
        onRetry: () =>
            ref.invalidate(baotaDockerContainersProvider(widget.serverId)),
      ),
      data: (items) {
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: _refresh),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.baota_containersCount(items.length),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.all(8),
                      minimumSize: Size.zero,
                      onPressed: _openResources,
                      child: Icon(
                        TablerIcons.layout_grid,
                        size: 18,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                    const SizedBox(width: 2),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      color: CupertinoColors.activeBlue
                          .resolveFrom(context)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                      onPressed: _addContainer,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            TablerIcons.plus,
                            size: 14,
                            color: CupertinoColors.activeBlue.resolveFrom(
                              context,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.baota_dockerAddTitle,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CupertinoColors.activeBlue.resolveFrom(
                                context,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.brand_docker,
                    title: l10n.baota_containersEmpty,
                    actionLabel: l10n.common_refresh,
                    onAction: _refresh,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 32),
                sliver: SliverList.list(
                  children: [
                    for (final container in items)
                      _ContainerCard(
                        container: container,
                        busy: _busy.contains(
                          container.id.isNotEmpty
                              ? container.id
                              : container.name,
                        ),
                        onOperate: (operation) =>
                            _operate(container, operation),
                        onSettings: () => _openSettings(container),
                        onOpen: () => _openDetail(container),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ContainerCard extends StatelessWidget {
  const _ContainerCard({
    required this.container,
    required this.busy,
    required this.onOperate,
    required this.onSettings,
    required this.onOpen,
  });

  final BaotaDockerContainer container;
  final bool busy;
  final ValueChanged<String> onOperate;
  final VoidCallback onSettings;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final running = container.isRunning;
    final color = running == true
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : running == false
        ? AppColors.secondaryLabel(context)
        : AppColors.tertiaryLabel(context);
    final state = container.state.isNotEmpty
        ? container.state
        : running == null
        ? l10n.common_unknown
        : running
        ? l10n.baota_statusRunning
        : l10n.baota_statusStopped;

    return PanelContainerCard(
      name: container.name,
      image: container.image,
      statusLabel: state,
      active: running,
      statusColor: color,
      icon: TablerIcons.brand_docker,
      meta: [
        if (container.ports.isNotEmpty)
          PanelContainerMeta(
            icon: TablerIcons.plug_connected,
            text: container.ports.join(' · '),
          ),
      ],
      busy: busy,
      onTap: onOpen,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (running == null)
            _MiniAction(
              key: const ValueKey('baota-container-toggle'),
              icon: TablerIcons.help_circle,
              color: AppColors.secondaryLabel(context),
              label: l10n.common_unknown,
              onTap: null,
            )
          else
            _MiniAction(
              key: const ValueKey('baota-container-toggle'),
              icon: running ? TablerIcons.player_stop : TablerIcons.player_play,
              color: running
                  ? CupertinoColors.systemRed.resolveFrom(context)
                  : CupertinoColors.systemGreen.resolveFrom(context),
              label: running ? l10n.containers_stop : l10n.containers_start,
              onTap: () => onOperate(running ? 'stop' : 'start'),
            ),
          const SizedBox(width: 8),
          _MiniAction(
            key: const ValueKey('baota-container-restart'),
            icon: TablerIcons.refresh,
            color: CupertinoColors.activeBlue.resolveFrom(context),
            label: l10n.containers_restart,
            onTap: () => onOperate('restart'),
          ),
          const SizedBox(width: 8),
          _MiniAction(
            key: const ValueKey('baota-container-settings'),
            icon: TablerIcons.settings,
            color: CupertinoColors.systemIndigo.resolveFrom(context),
            label: l10n.baota_dockerSettings,
            onTap: onSettings,
          ),
        ],
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = onTap == null
        ? AppColors.tertiaryLabel(context)
        : color;
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      minimumSize: Size.zero,
      color: effectiveColor.withValues(alpha: 0.1),
      disabledColor: CupertinoColors.systemGrey.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: effectiveColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: effectiveColor,
            ),
          ),
        ],
      ),
    );
  }
}
