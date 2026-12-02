import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/generated/app_localizations.dart';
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
    final color = panelTypeColor(context, panelType);
    final product = panelProductLabel(l10n, panelType);
    final editionLabel = panelEditionLabel(l10n, edition);
    // 紧凑样式默认只显示产品名，但专业版/企业版是付费权益，首页也必须
    // 让用户一眼看到，否则会误以为授权没有生效。
    final showTier =
        showEdition &&
        edition != PanelEdition.unknown &&
        (!compact || edition.isPro);
    final label = showTier
        ? l10n.panel_badgeLabel(product, editionLabel)
        : product;

    return AppMetaChip(
      icon: panelTypeIcon(panelType),
      label: label,
      color: color,
      height: compact ? 18 : 20,
      fontSize: compact ? 9.5 : 10.5,
      iconSize: compact ? 10 : 11,
      horizontalPadding: compact ? 5 : 7,
    );
  }
}
