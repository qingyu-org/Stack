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

/// WAF 只读列表页，用于展示面板已开放但参数/写入契约尚未实测的分区。
///
/// 使用面板原始结构做宽容解析：只展示能识别的字段，不把未知字段编造成
/// 业务含义；编辑动作仍引导用户在面板中完成。
class BaotaWafReadOnlyListPage extends ConsumerStatefulWidget {
  const BaotaWafReadOnlyListPage({
    super.key,
    required this.serverId,
    required this.title,
    this.method,
    this.route,
    this.params = const {},
  }) : assert(method != null || route != null);

  final int serverId;
  final String title;
  final String? method;
  final String? route;
  final Map<String, Object?> params;

  @override
  ConsumerState<BaotaWafReadOnlyListPage> createState() =>
      _BaotaWafReadOnlyListPageState();
}

class _BaotaWafReadOnlyListPageState
    extends ConsumerState<BaotaWafReadOnlyListPage> {
  Future<List<Map<String, dynamic>>>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    final api = BaotaWafApi(BaotaApi(client));
    final data = widget.route != null
        ? await api.callRoute(widget.route!, widget.params)
        : await api.callMethod(widget.method!, widget.params);
    if (data is Map && data['status'] == false) {
      throw Exception('${data['msg'] ?? ''}');
    }
    final rows = baotaRawList(data);
    final parsed = [
      for (final row in rows)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    if (parsed.isEmpty && data is Map) {
      // 部分接口返回单个对象；也允许展示。
      return [Map<String, dynamic>.from(data)];
    }
    return parsed;
  }

  void _refresh() {
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: widget.title,
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: _refresh,
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.fromLTRB(10, 80, 10, 0),
              child: PanelListSkeleton(itemCount: 4, itemHeight: 74),
            );
          }
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.only(top: 80),
              child: AppEmptyState(
                icon: TablerIcons.alert_triangle,
                title: l10n.baota_wafListLoadFailed,
                subtitle: '${snapshot.error}',
                actionLabel: l10n.common_retry,
                onAction: _refresh,
              ),
            );
          }
          final rows = snapshot.data ?? const [];
          return ListView(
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
              _ReadOnlyHint(text: l10n.baota_wafReadOnlyHint),
              const SizedBox(height: 10),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.database_off,
                    title: l10n.baota_wafEmptyRows,
                  ),
                )
              else
                for (final row in rows.take(150))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: BaotaWafRowCard(row: row),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _ReadOnlyHint extends StatelessWidget {
  const _ReadOnlyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          TablerIcons.info_circle,
          size: 13,
          color: AppColors.tertiaryLabel(context),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ),
      ],
    );
  }
}
