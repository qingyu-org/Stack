import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_acme_api.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import 'baota_ssl_dns_page.dart';

/// 申请 Let's Encrypt（ACME）证书。
///
/// 支持 HTTP 文件验证与 DNS API 验证。HTTP 验证提交后轮询订单状态，
/// 签发成功后自动部署到站点；DNS 验证要求面板已配置 DNS API 密钥。
class BaotaSslApplyPage extends ConsumerStatefulWidget {
  const BaotaSslApplyPage({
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
  ConsumerState<BaotaSslApplyPage> createState() => _BaotaSslApplyPageState();
}

class _BaotaSslApplyPageState extends ConsumerState<BaotaSslApplyPage> {
  final _domainsController = TextEditingController();
  String _authType = 'http';
  bool _wildcard = false;
  bool _submitting = false;
  String? _statusText;

  @override
  void initState() {
    super.initState();
    _domainsController.text = widget.siteName;
  }

  @override
  void dispose() {
    _domainsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_sslApplyTitle,
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 8,
          16,
          40,
        ),
        children: [
          PanelListCard(
            padding: const EdgeInsets.all(14),
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_sslDomains,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(height: 6),
                CupertinoTextField(
                  controller: _domainsController,
                  maxLines: 3,
                  minLines: 1,
                  placeholder: widget.siteName,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.tertiaryBackground(
                      context,
                    ).withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  l10n.baota_sslAuthType,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(height: 8),
                CupertinoSlidingSegmentedControl<String>(
                  groupValue: _authType,
                  onValueChanged: (value) {
                    if (value == null) return;
                    setState(() => _authType = value);
                  },
                  children: {
                    'http': Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Text(l10n.baota_sslAuthHttp),
                    ),
                    'dns': Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Text(l10n.baota_sslAuthDns),
                    ),
                  },
                ),
                if (_authType == 'dns') ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.baota_sslDnsHint,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: CupertinoColors.systemOrange.resolveFrom(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    onPressed: () => Navigator.of(context).push(
                      CupertinoPageRoute<void>(
                        builder: (_) =>
                            BaotaSslDnsPage(serverId: widget.serverId),
                      ),
                    ),
                    child: Text(
                      l10n.baota_sslDnsConfigure,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.baota_sslAutoWildcard,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    CupertinoSwitch(
                      value: _wildcard,
                      onChanged: (value) => setState(() => _wildcard = value),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_statusText != null) ...[
            const SizedBox(height: 12),
            Text(
              _statusText!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
          const SizedBox(height: 20),
          CupertinoButton.filled(
            borderRadius: BorderRadius.circular(14),
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const CupertinoActivityIndicator(
                    radius: 9,
                    color: CupertinoColors.white,
                  )
                : Text(l10n.baota_sslApply),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final domains = _domainsController.text
        .split(RegExp(r'[\n,，\s]+'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    if (domains.isEmpty) {
      showAppErrorToast(l10n.baota_sslDomains);
      return;
    }
    setState(() {
      _submitting = true;
      _statusText = null;
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final api = BaotaAcmeApi(client);
      final apply = await api.applyCert(
        siteId: widget.siteId,
        domains: domains,
        authType: _authType,
        authTo: _authType == 'dns'
            ? 'dns'
            : (widget.sitePath.isEmpty
                  ? '/www/wwwroot/${widget.siteName}'
                  : widget.sitePath),
        autoWildcard: _wildcard,
      );
      if (apply.index.isEmpty) {
        throw Exception('面板未返回证书订单 ID');
      }
      if (_authType == 'dns') {
        setState(() => _statusText = l10n.baota_sslApplyingDns);
        await api.applyDnsAuth(apply.index);
        await api.deployToSite(index: apply.index, siteName: widget.siteName);
      } else {
        setState(() => _statusText = l10n.baota_sslApplyPending);
        final issued = await _waitForIssued(api, apply.index);
        if (!issued) {
          if (!mounted) return;
          showAppSuccessToast(l10n.baota_sslApplyPending);
          Navigator.of(context).pop(true);
          return;
        }
        await api.deployToSite(index: apply.index, siteName: widget.siteName);
      }
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_sslApplySuccess);
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<bool> _waitForIssued(BaotaAcmeApi api, String index) async {
    for (var i = 0; i < 12; i++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!mounted) return false;
      try {
        final order = await api.getOrder(index);
        if (order == null) continue;
        if (order.isIssued) return true;
        if (order.status.toLowerCase() == 'invalid') return false;
        setState(() {
          _statusText = '${context.l10n.baota_sslApplyPending} '
              '(${order.status})';
        });
      } catch (_) {
        // 轮询失败不终止，下一轮继续。
      }
    }
    return false;
  }
}
