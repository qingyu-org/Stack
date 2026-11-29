import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../providers/baota_providers.dart';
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
        if (items.isEmpty) {
          return BaotaEmptyView(
            icon: TablerIcons.brand_docker,
            title: l10n.baota_containersEmpty,
            onRefresh: _refresh,
          );
        }
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: _refresh),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 32),
              sliver: SliverList.list(
                children: [
                  for (final container in items)
                    _ContainerCard(
                      container: container,
                      busy: _busy.contains(
                        container.id.isNotEmpty ? container.id : container.name,
                      ),
                      onOperate: (operation) => _operate(container, operation),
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
  });

  final BaotaDockerContainer container;
  final bool busy;
  final ValueChanged<String> onOperate;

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

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(TablerIcons.brand_docker, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      container.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.label(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      container.image.isEmpty ? '—' : container.image,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  state,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (container.ports.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              container.ports.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(child: CupertinoActivityIndicator(radius: 8)),
            )
          else
            Row(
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
                    icon: running
                        ? TablerIcons.player_stop
                        : TablerIcons.player_play,
                    color: running
                        ? CupertinoColors.systemRed.resolveFrom(context)
                        : CupertinoColors.systemGreen.resolveFrom(context),
                    label: running
                        ? l10n.containers_stop
                        : l10n.containers_start,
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
              ],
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
