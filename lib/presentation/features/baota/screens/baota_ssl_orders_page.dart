import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_acme_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import 'baota_ssl_apply_page.dart';

/// ACME 证书订单：申请、续期与部署。
class BaotaSslOrdersPage extends ConsumerStatefulWidget {
  const BaotaSslOrdersPage({
    super.key,
    required this.serverId,
    required this.siteId,
    required this.siteName,
    required this.sitePath,
  });

  final int serverId;
  final int siteId;
  final String siteName;
  final String sitePath;

  @override
  ConsumerState<BaotaSslOrdersPage> createState() =>
      _BaotaSslOrdersPageState();
}

class _BaotaSslOrdersPageState extends ConsumerState<BaotaSslOrdersPage> {
  List<BaotaAcmeOrder> _orders = const [];
  bool _loading = true;
  Object? _error;
  String? _busyIndex;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final orders = await BaotaAcmeApi(client).getOrders();
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_sslOrders,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: _apply,
        child: const Icon(TablerIcons.plus, size: 20),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.fromLTRB(16, 24, 16, 16),
              child: PanelListSkeleton(itemCount: 4, itemHeight: 92),
            )
          : _error != null
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 48, 16, 16),
              child: AppEmptyState(
                icon: TablerIcons.alert_triangle,
                title: l10n.baota_sslLoadFailed,
                subtitle: '$_error',
                actionLabel: l10n.common_retry,
                onAction: _load,
              ),
            )
          : ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                FrostedScaffold.contentTopPadding(context) + 8,
                16,
                32,
              ),
              children: [
                CupertinoButton.filled(
                  borderRadius: BorderRadius.circular(12),
                  onPressed: _apply,
                  child: Text(l10n.baota_sslApply),
                ),
                const SizedBox(height: 16),
                if (_orders.isEmpty)
                  AppEmptyState(
                    icon: TablerIcons.certificate_off,
                    title: l10n.baota_sslNoOrders,
                  )
                else
                  for (final order in _orders)
                    _OrderCard(
                      order: order,
                      busy: _busyIndex == order.index,
                      onRenew: () => _renew(order),
                      onDeploy: () => _deploy(order),
                    ),
              ],
            ),
    );
  }

  Future<void> _apply() async {
    final changed = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => BaotaSslApplyPage(
          serverId: widget.serverId,
          siteId: widget.siteId,
          siteName: widget.siteName,
          sitePath: widget.sitePath,
        ),
      ),
    );
    if (changed == true && mounted) await _load();
  }

  Future<void> _renew(BaotaAcmeOrder order) async {
    if (_busyIndex != null) return;
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_sslRenew,
      content: '${order.domains.join(', ')}',
      confirmText: l10n.baota_sslRenew,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyIndex = order.index);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaAcmeApi(client).renew(order.index);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_sslRenewed);
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busyIndex = null);
    }
  }

  Future<void> _deploy(BaotaAcmeOrder order) async {
    if (_busyIndex != null) return;
    final l10n = context.l10n;
    setState(() => _busyIndex = order.index);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaAcmeApi(
        client,
      ).deployToSite(index: order.index, siteName: widget.siteName);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_sslDeployed);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busyIndex = null);
    }
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.busy,
    required this.onRenew,
    required this.onDeploy,
  });

  final BaotaAcmeOrder order;
  final bool busy;
  final VoidCallback onRenew;
  final VoidCallback onDeploy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final expires = order.expiresAt;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: CupertinoColors.systemGreen
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              TablerIcons.certificate,
              size: 19,
              color: CupertinoColors.systemGreen,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        order.domains.isEmpty
                            ? order.index
                            : order.domains.join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    StatusPill(
                      label: order.status.isEmpty
                          ? l10n.common_unknown
                          : order.status,
                      active: order.isIssued,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (order.authType.isNotEmpty) order.authType.toUpperCase(),
                    if (expires != null) _date(expires),
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: CupertinoActivityIndicator(radius: 8),
            )
          else ...[
            CupertinoButton(
              padding: const EdgeInsets.all(7),
              minimumSize: Size.zero,
              onPressed: onRenew,
              child: Icon(
                TablerIcons.refresh,
                size: 17,
                color: AppColors.secondaryLabel(context),
              ),
            ),
            CupertinoButton(
              padding: const EdgeInsets.all(7),
              minimumSize: Size.zero,
              onPressed: onDeploy,
              child: Icon(
                TablerIcons.upload,
                size: 17,
                color: CupertinoColors.activeBlue.resolveFrom(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _date(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)}';
  }
}
