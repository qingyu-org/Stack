import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/generated/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/l10n_x.dart';
import '../../../domain/entities/panel_edition.dart';
import '../../../domain/entities/panel_type.dart';
import 'app_meta_chip.dart';

String panelEditionLabel(AppLocalizations l10n, PanelEdition edition) {
  return switch (edition) {
    PanelEdition.pro => l10n.panel_editionPro,
    PanelEdition.enterprise => l10n.panel_editionEnterprise,
    PanelEdition.community => l10n.panel_editionCommunity,
    PanelEdition.basic => l10n.panel_editionBasic,
    PanelEdition.unknown => l10n.panel_editionUnknown,
  };
}

String panelProductLabel(AppLocalizations l10n, PanelType type) {
  return switch (type) {
    PanelType.onePanel => l10n.panel_labelOnePanel,
    PanelType.baota => l10n.panel_labelBaota,
    PanelType.bareMetal => 'SSH',
  };
}

IconData panelTypeIcon(PanelType type) {
  return switch (type) {
    PanelType.onePanel => TablerIcons.layout_dashboard,
    PanelType.baota => TablerIcons.server_cog,
    PanelType.bareMetal => TablerIcons.terminal_2,
  };
}

Color panelTypeColor(BuildContext context, PanelType type) {
  return switch (type) {
    PanelType.onePanel => CupertinoColors.activeBlue.resolveFrom(context),
    PanelType.baota => CupertinoColors.systemGreen.resolveFrom(context),
    PanelType.bareMetal => CupertinoColors.systemTeal.resolveFrom(context),
  };
}

/// 面板产品 + 版本档位徽标。
///
/// 产品类型（1Panel / 宝塔 / SSH）和授权档位（专业版 / 社区版等）是两类
/// 不同信息，拆成两个独立标签展示，避免连成一个长标签后难以扫读。
class PanelBadge extends StatelessWidget {
  const PanelBadge({
    super.key,
    required this.panelType,
    required this.edition,
    this.compact = false,
    this.showEdition = true,
  });

  final PanelType panelType;
  final PanelEdition edition;
  final bool compact;
  final bool showEdition;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final productColor = panelTypeColor(context, panelType);
    final editionColor = switch (edition) {
      PanelEdition.pro => CupertinoColors.activeBlue.resolveFrom(context),
      PanelEdition.enterprise => CupertinoColors.systemPurple.resolveFrom(
        context,
      ),
      PanelEdition.basic => CupertinoColors.systemOrange.resolveFrom(context),
      PanelEdition.community => AppColors.secondaryLabel(context),
      PanelEdition.unknown => AppColors.secondaryLabel(context),
    };
    final showTier = showEdition && edition != PanelEdition.unknown;
    final height = compact ? 18.0 : 20.0;
    final fontSize = compact ? 9.5 : 10.5;
    final horizontalPadding = compact ? 5.0 : 7.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppMetaChip(
          icon: panelTypeIcon(panelType),
          label: panelProductLabel(l10n, panelType),
          color: productColor,
          height: height,
          fontSize: fontSize,
          iconSize: compact ? 10 : 11,
          horizontalPadding: horizontalPadding,
        ),
        if (showTier) ...[
          const SizedBox(width: 4),
          AppMetaChip(
            label: panelEditionLabel(l10n, edition),
            color: editionColor,
            height: height,
            fontSize: fontSize,
            horizontalPadding: horizontalPadding,
          ),
        ],
      ],
    );
  }
}
