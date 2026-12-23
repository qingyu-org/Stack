import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../domain/entities/server.dart';
import '../../../../domain/entities/panel_type.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../../common/components/app_meta_chip.dart';
import '../../../common/components/panel_badge.dart';
import '../providers/servers_provider.dart';
import '../providers/ssh_servers_provider.dart';
import 'server_card_compact.dart';
import 'server_card_metrics.dart';
import 'server_card_shared.dart';
import 'server_card_simple.dart';
import 'server_card_terminal.dart';

class ServerCard extends ConsumerWidget {
  const ServerCard({
    super.key,
    required this.server,
    this.onTap,
    this.isSelected = false,
    this.style = ServerCardStyle.simple,
  });

  final Server server;
  final VoidCallback? onTap;
  final bool isSelected;
  final ServerCardStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = server.sshEnabled
        ? ref.watch(sshDashboardSnapshotProvider(server.id))
        : ref.watch(serverDashboardSnapshotProvider(server.id));
    final snapshotData = snapshot.valueOrNull;
    final dashboard = snapshotData?.dashboard;
    final status = ServerCardStatus.fromSnapshot(
      isLoading: snapshot.isLoading,
      hasData: dashboard != null,
      hasError: snapshot.hasError,
      latencyMs: snapshotData?.fetchMs,
    );
    final titleBadge = _ServerProtocolBadges(server: server);

    return switch (style) {
      ServerCardStyle.simple => SimpleServerCard(
        server: server,
        dashboard: dashboard,
        status: status,
        onTap: onTap,
        isSelected: isSelected,
        loading: status.isLoading && !status.hasData,
        showCounts: true,
        titleBadge: titleBadge,
        showIpButton: false,
      ),
      ServerCardStyle.terminal => TerminalServerCard(
        server: server,
        dashboard: dashboard,
        status: status,
        onTap: onTap,
        isSelected: isSelected,
        loading: status.isLoading && !status.hasData,
        titleBadge: titleBadge,
        showIpButton: false,
      ),
      ServerCardStyle.compact => CompactServerCard(
        server: server,
        dashboard: dashboard,
        status: status,
        onTap: onTap,
        isSelected: isSelected,
        loading: status.isLoading && !status.hasData,
        titleBadge: titleBadge,
        showIpButton: false,
      ),
      ServerCardStyle.metrics => MetricsServerCard(
        server: server,
        dashboard: dashboard,
        status: status,
        onTap: onTap,
        isSelected: isSelected,
        loading: status.isLoading && !status.hasData,
        titleBadge: titleBadge,
        showIpButton: false,
      ),
    };
  }
}

class _ServerProtocolBadges extends StatelessWidget {
  const _ServerProtocolBadges({required this.server});

  final Server server;

  @override
  Widget build(BuildContext context) {
    final types = server.enabledPanelTypes;
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final type in types)
          if (type == PanelType.bareMetal)
            AppMetaChip(
              icon: TablerIcons.terminal_2,
              label: 'SSH',
              color: CupertinoColors.systemTeal.resolveFrom(context),
              height: 18,
              fontSize: 9,
              iconSize: 10,
              horizontalPadding: 5,
            )
          else
            PanelBadge(
              panelType: type,
              edition: server.effectiveEditionFor(type),
              compact: true,
            ),
      ],
    );
  }
}
