import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../data/services/ssh/ssh_containers.dart';
import '../../../common/components/panel_container_card.dart';

class SshContainerCard extends StatelessWidget {
  const SshContainerCard({
    super.key,
    required this.container,
    required this.onTap,
    this.onStart,
    this.onStop,
    this.onRestart,
  });

  final SshContainer container;
  final VoidCallback onTap;
  final VoidCallback? onStart;
  final VoidCallback? onStop;
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context) {
    final paused = container.isPaused;
    final statusColor = container.isRunning
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : paused
        ? CupertinoColors.systemYellow.resolveFrom(context)
        : CupertinoColors.systemGrey.resolveFrom(context);
    final compose = [
      if (container.composeProject.isNotEmpty) container.composeProject,
      if (container.composeService.isNotEmpty) container.composeService,
    ].join(' / ');
    final ports = _prettyPorts(container.ports);

    return PanelContainerCard(
      name: container.name.isEmpty ? container.shortId : container.name,
      image: container.image,
      statusLabel: container.state.toUpperCase(),
      active: container.isRunning,
      statusColor: statusColor,
      icon: TablerIcons.box,
      onTap: onTap,
      meta: [
        if (compose.isNotEmpty)
          PanelContainerMeta(
            icon: TablerIcons.stack_2,
            text: '${context.l10n.ssh_containers_compose} · $compose',
          ),
        if (container.status.isNotEmpty)
          PanelContainerMeta(
            icon: TablerIcons.info_circle,
            text: container.status,
          ),
        if (ports.isNotEmpty)
          PanelContainerMeta(
            icon: TablerIcons.plug_connected,
            text: '${context.l10n.ssh_containers_ports} · $ports',
          ),
      ],
      footer: Row(
        children: [
          Expanded(
            child: _CardAction(
              icon: TablerIcons.player_play,
              label: context.l10n.ssh_containers_start,
              color: CupertinoColors.systemGreen,
              enabled: !container.isRunning && !paused,
              onTap: onStart,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _CardAction(
              icon: TablerIcons.player_stop,
              label: context.l10n.ssh_containers_stop,
              color: CupertinoColors.systemRed,
              enabled: container.isRunning,
              onTap: onStop,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _CardAction(
              icon: TablerIcons.refresh,
              label: context.l10n.ssh_containers_restart,
              color: CupertinoColors.systemBlue,
              enabled: container.isRunning,
              onTap: onRestart,
            ),
          ),
        ],
      ),
    );
  }

  String _prettyPorts(String raw) {
    final parts = <String>[];
    for (final value in raw.split(',')) {
      final port = value.trim();
      if (port.isEmpty || parts.contains(port)) continue;
      parts.add(port);
    }
    return parts.join('  ·  ');
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({
    required this.icon,
    required this.label,
    required this.color,
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.35,
        child: Container(
          height: 34,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
