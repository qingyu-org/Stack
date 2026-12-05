import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_waf_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../../data/dto/baota/baota_parsing.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../widgets/baota_waf_row_card.dart';

/// WAF 黑白名单只读浏览：IP / UA / URL 六类规则。
class BaotaWafListsPage extends ConsumerStatefulWidget {
  const BaotaWafListsPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaWafListsPage> createState() => _BaotaWafListsPageState();
}

class _BaotaWafListsPageState extends ConsumerState<BaotaWafListsPage> {
  static const _rules = [
    'ip_white',
    'ip_black',
    'ua_white',
    'ua_black',
    'url_white',
    'url_black',
  ];

  String _selected = _rules.first;
  Future<List<Map<String, dynamic>>>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load(_selected);
  }

  Future<List<Map<String, dynamic>>> _load(String rule) async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    final data = await BaotaWafApi(
      BaotaApi(client),
    ).callMethod('get_rule', {'ruleName': rule});
    if (data is Map && data['status'] == false) {
      throw Exception('${data['msg'] ?? ''}');
    }
    final rows = baotaRawList(data);
    return [
      for (final row in rows)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  void _select(String rule) {
    if (rule == _selected) return;
    setState(() {
      _selected = rule;
      _future = _load(rule);
    });
  }

  String _label(String rule, BuildContext context) {
    final l10n = context.l10n;
    return switch (rule) {
      'ip_white' => l10n.baota_wafIpWhite,
      'ip_black' => l10n.baota_wafIpBlack,
      'ua_white' => l10n.baota_wafUaWhite,
      'ua_black' => l10n.baota_wafUaBlack,
      'url_white' => l10n.baota_wafUrlWhite,
      'url_black' => l10n.baota_wafUrlBlack,
      _ => rule,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_wafLists,
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: () => setState(() => _future = _load(_selected)),
          ),
        ],
      ),
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          10,
          FrostedScaffold.contentTopPadding(context) + 16,
          10,
          32,
        ),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final rule in _rules)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      color: rule == _selected
                          ? CupertinoColors.activeBlue.resolveFrom(context)
                          : AppColors.tertiaryBackground(
                              context,
                            ).withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(9),
                      onPressed: () => _select(rule),
                      child: Text(
                        _label(rule, context),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: rule == _selected
                              ? CupertinoColors.white
                              : AppColors.secondaryLabel(context),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                TablerIcons.info_circle,
                size: 13,
                color: AppColors.tertiaryLabel(context),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  l10n.baota_wafReadOnlyHint,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 320,
                  child: PanelListSkeleton(itemCount: 4, itemHeight: 74),
                );
              }
              if (snapshot.hasError) {
                return Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.alert_triangle,
                    title: l10n.baota_wafListLoadFailed,
                    subtitle: '${snapshot.error}',
                    actionLabel: l10n.common_retry,
                    onAction: () => setState(() => _future = _load(_selected)),
                  ),
                );
              }
              final rows = snapshot.data ?? const [];
              if (rows.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.database_off,
                    title: l10n.baota_wafEmptyRows,
                  ),
                );
              }
              return Column(
                children: [
                  for (final row in rows.take(150))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: BaotaWafRowCard(row: row),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
