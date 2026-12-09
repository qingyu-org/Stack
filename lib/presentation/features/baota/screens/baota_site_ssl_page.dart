import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_site_extra_api.dart';
import '../../../../data/api/baota_api.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../../websites/providers/website_detail_provider.dart';
import '../providers/baota_providers.dart';
import '../providers/baota_ssl_provider.dart';
import 'baota_ssl_orders_page.dart';

/// 宝塔站点 HTTPS 管理：查看证书、部署 PEM 证书、强制跳转与关闭 SSL。
///
/// 取代此前复用 1Panel 的 HTTPS 表单：宝塔只接收 `key`（私钥）和 `csr`
/// （证书）文本，没有 ACME 账号或证书列表的概念。
class BaotaSiteSslPage extends ConsumerStatefulWidget {
  const BaotaSiteSslPage({
    super.key,
    required this.serverId,
    required this.websiteId,
    required this.siteName,
  });

  final int serverId;
  final int websiteId;
  final String siteName;

  @override
  ConsumerState<BaotaSiteSslPage> createState() => _BaotaSiteSslPageState();
}

class _BaotaSiteSslPageState extends ConsumerState<BaotaSiteSslPage> {
  final _certificate = TextEditingController();
  final _privateKey = TextEditingController();
  final Map<String, bool> _tlsProtocols = {};
  bool _tlsLoading = true;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _loadTlsProtocols();
  }

  Future<void> _loadTlsProtocols() async {
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final protocols = await BaotaSiteExtraApi(
        client,
      ).getTlsProtocols(siteName: widget.siteName);
      if (!mounted) return;
      setState(() {
        _tlsProtocols
          ..clear()
          ..addAll(protocols.values);
        _tlsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _tlsLoading = false);
    }
  }

  Future<void> _setTlsProtocol(String protocol, bool enabled) async {
    if (_busy != null) return;
    final previous = Map<String, bool>.from(_tlsProtocols);
    setState(() {
      _tlsProtocols[protocol] = enabled;
      _busy = 'tls-$protocol';
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaSiteExtraApi(client).setTlsProtocols(
        siteName: widget.siteName,
        protocols: {protocol: enabled},
      );
      if (!mounted) return;
      showAppSuccessToast(context.l10n.baota_tlsSaved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _tlsProtocols
          ..clear()
          ..addAll(previous);
      });
      showAppErrorToast(
        context.l10n.baota_operationFailed,
        description: '$error',
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  BaotaSiteSslKey get _key =>
      (serverId: widget.serverId, siteName: widget.siteName);

  @override
  void dispose() {
    _certificate.dispose();
    _privateKey.dispose();
    super.dispose();
  }

  Future<BaotaApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaApi(client);
  }

  void _notifyChanged() {
    ref.invalidate(baotaSiteSslProvider(_key));
    ref.invalidate(websiteDetailProvider(widget.websiteId));
  }

  Future<void> _deploy(BaotaSiteSslSnapshot snapshot) async {
    final l10n = context.l10n;
    final certificate = _certificate.text.trim();
    final privateKey = _privateKey.text.trim();
    if (certificate.isEmpty || privateKey.isEmpty) {
      showAppErrorToast(l10n.baota_sslInvalid);
      return;
    }
    if (snapshot.enabled) {
      final confirmed = await showAppConfirmSheet(
        context,
        title: l10n.baota_sslDeployConfirmTitle,
        content: l10n.baota_sslDeployConfirmContent,
        icon: TablerIcons.shield_lock,
        confirmText: l10n.baota_sslDeploy,
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _busy = 'deploy');
    try {
      final api = await _api();
      await api.deploySiteSsl(
        siteName: widget.siteName,
        certificate: certificate,
        privateKey: privateKey,
      );
      _certificate.clear();
      _privateKey.clear();
      if (!mounted) return;
      _notifyChanged();
      showAppSuccessToast(l10n.baota_sslDeployed);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _setHttpToHttps(bool enabled) async {
    final l10n = context.l10n;
    if (_busy != null) return;
    setState(() => _busy = 'redirect');
    try {
      final api = await _api();
      await api.setSiteHttpToHttps(siteName: widget.siteName, enabled: enabled);
      if (!mounted) return;
      _notifyChanged();
      showAppSuccessToast(l10n.baota_sslForceHttpsSaved);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _closeSsl() async {
    final l10n = context.l10n;
    if (_busy != null) return;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_sslClose,
      content: l10n.baota_sslCloseConfirm,
      icon: TablerIcons.lock_open,
      confirmText: l10n.baota_sslClose,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = 'close');
    try {
      final api = await _api();
      await api.closeSsl(widget.siteName);
      if (!mounted) return;
      _notifyChanged();
      showAppSuccessToast(l10n.baota_sslClosed);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _openAcmeOrders() async {
    final sites =
        ref.read(baotaSitesProvider(widget.serverId)).valueOrNull ??
        const [];
    var sitePath = '';
    for (final site in sites) {
      if (site.name == widget.siteName || site.id == '${widget.websiteId}') {
        sitePath = site.path;
        break;
      }
    }
    final changed = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => BaotaSslOrdersPage(
          serverId: widget.serverId,
          siteId: widget.websiteId,
          siteName: widget.siteName,
          sitePath: sitePath,
        ),
      ),
    );
    if (changed == true && mounted) _notifyChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaSiteSslProvider(_key));
    return FrostedScaffold(
      title: l10n.baota_sslTitle,
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: FrostedScaffold.contentTopPadding(context) + 8,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            sliver: async.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 3,
                itemHeight: 96,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.shield_lock,
                    title: l10n.baota_sslLoadFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: () => ref.invalidate(baotaSiteSslProvider(_key)),
                  ),
                ),
              ),
              data: (snapshot) => SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StatusCard(snapshot: snapshot),
                    const SizedBox(height: 6),
                    _DeployCard(
                      certificate: _certificate,
                      privateKey: _privateKey,
                      busy: _busy == 'deploy',
                      onDeploy: _busy == null ? () => _deploy(snapshot) : null,
                    ),
                    const SizedBox(height: 6),
                    _AcmeCard(
                      onOpen: () => _openAcmeOrders(),
                    ),
                    if (!_tlsLoading && _tlsProtocols.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      _TlsCard(
                        protocols: _tlsProtocols,
                        busy: _busy,
                        onChanged: _setTlsProtocol,
                      ),
                    ],
                    if (snapshot.enabled) ...[
                      const SizedBox(height: 6),
                      _ForceHttpsCard(
                        enabled: snapshot.httpToHttps,
                        busy: _busy == 'redirect',
                        onChanged: _busy == null ? _setHttpToHttps : null,
                      ),
                      const SizedBox(height: 18),
                      _CloseSslButton(
                        busy: _busy == 'close',
                        onPressed: _busy == null ? _closeSsl : null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AcmeCard extends StatelessWidget {
  const _AcmeCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      margin: EdgeInsets.zero,
      onTap: onOpen,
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
                Text(
                  l10n.baota_sslOrders,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.baota_sslOrdersSubtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            TablerIcons.chevron_right,
            size: 17,
            color: AppColors.tertiaryLabel(context),
          ),
        ],
      ),
    );
  }
}

class _TlsCard extends StatelessWidget {
  const _TlsCard({
    required this.protocols,
    required this.busy,
    required this.onChanged,
  });

  final Map<String, bool> protocols;
  final String? busy;
  final void Function(String protocol, bool enabled) onChanged;

  @override
  Widget build(BuildContext context) {
    const keys = ['TLSv1', 'TLSv1.1', 'TLSv1.2', 'TLSv1.3'];
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          for (final key in keys)
            if (protocols.containsKey(key))
              SizedBox(
                height: 46,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        key,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    if (busy == 'tls-$key')
                      const CupertinoActivityIndicator(radius: 8)
                    else
                      CupertinoSwitch(
                        value: protocols[key] ?? false,
                        onChanged: (value) => onChanged(key, value),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.snapshot});

  final BaotaSiteSslSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = _providerLabel(context, snapshot);
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: Column(
        children: [
          SizedBox(
            height: 56,
            child: Row(
              children: [
                Icon(
                  TablerIcons.shield_check,
                  size: 18,
                  color: snapshot.enabled
                      ? CupertinoColors.systemGreen.resolveFrom(context)
                      : AppColors.secondaryLabel(context),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.baota_sslStatus,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        snapshot.enabled
                            ? l10n.websites_httpsEnabled
                            : l10n.baota_sslNotDeployed,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: snapshot.enabled
                      ? l10n.baota_enabled
                      : l10n.baota_disabled,
                  active: snapshot.enabled,
                ),
              ],
            ),
          ),
          if (snapshot.enabled) ...[
            const _CardDivider(),
            if (provider.isNotEmpty)
              _InfoRow(label: l10n.baota_sslProvider, value: provider),
            if (snapshot.expireDate.isNotEmpty)
              _InfoRow(
                label: l10n.baota_sslExpires,
                value: _dateLabel(snapshot.expireDate),
              ),
            if (snapshot.domains.isNotEmpty)
              _InfoRow(
                label: l10n.baota_sslDomains,
                value: snapshot.domains.join(' · '),
              ),
            if (snapshot.tlsVersions.isNotEmpty)
              _InfoRow(
                label: l10n.baota_sslTlsVersions,
                value: snapshot.tlsVersions.join(' · '),
              ),
          ],
        ],
      ),
    );
  }

  static String _providerLabel(
    BuildContext context,
    BaotaSiteSslSnapshot snapshot,
  ) {
    final l10n = context.l10n;
    return switch (snapshot.type) {
      '1' => l10n.baota_sslProviderLetsEncrypt,
      '2' => l10n.baota_sslProviderDns,
      '3' => l10n.baota_sslProviderSelfSigned,
      '4' => l10n.baota_sslProviderCustom,
      _ => snapshot.provider,
    };
  }

  static String _dateLabel(String value) {
    final parsed = DateTime.tryParse(value)?.toLocal();
    if (parsed == null) return value;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${parsed.year}-${two(parsed.month)}-${two(parsed.day)}';
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: AppColors.label(context)),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeployCard extends StatelessWidget {
  const _DeployCard({
    required this.certificate,
    required this.privateKey,
    required this.busy,
    required this.onDeploy,
  });

  final TextEditingController certificate;
  final TextEditingController privateKey;
  final bool busy;
  final Future<void> Function()? onDeploy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                TablerIcons.certificate,
                size: 17,
                color: AppColors.secondaryLabel(context),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.baota_sslDeployTitle,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.label(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.baota_sslDeployHint,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 12),
          _PemField(
            label: l10n.baota_sslCertificate,
            placeholder: l10n.baota_sslCertificatePlaceholder,
            controller: certificate,
          ),
          const SizedBox(height: 10),
          _PemField(
            label: l10n.baota_sslPrivateKey,
            placeholder: l10n.baota_sslPrivateKeyPlaceholder,
            controller: privateKey,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(vertical: 9),
              minimumSize: Size.zero,
              color: CupertinoColors.activeBlue.resolveFrom(context),
              borderRadius: BorderRadius.circular(9),
              onPressed: busy ? null : onDeploy,
              child: busy
                  ? const CupertinoActivityIndicator(
                      radius: 8,
                      color: CupertinoColors.white,
                    )
                  : Text(
                      l10n.baota_sslDeploy,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CupertinoColors.white,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PemField extends StatelessWidget {
  const _PemField({
    required this.label,
    required this.placeholder,
    required this.controller,
  });

  final String label;
  final String placeholder;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 6),
        CupertinoTextField(
          controller: controller,
          minLines: 4,
          maxLines: 7,
          keyboardType: TextInputType.multiline,
          textAlignVertical: TextAlignVertical.top,
          autocorrect: false,
          enableSuggestions: false,
          placeholder: placeholder,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(9),
          ),
          style: TextStyle(
            fontSize: 11,
            height: 1.4,
            fontFamily: 'monospace',
            color: AppColors.label(context),
          ),
        ),
      ],
    );
  }
}

class _ForceHttpsCard extends StatelessWidget {
  const _ForceHttpsCard({
    required this.enabled,
    required this.busy,
    required this.onChanged,
  });

  final bool enabled;
  final bool busy;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      child: Row(
        children: [
          Icon(
            TablerIcons.arrows_exchange,
            size: 17,
            color: AppColors.secondaryLabel(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.baota_sslForceHttps,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.baota_sslForceHttpsHint,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (busy)
            const CupertinoActivityIndicator(radius: 8)
          else
            CupertinoSwitch(value: enabled, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _CloseSslButton extends StatelessWidget {
  const _CloseSslButton({required this.busy, required this.onPressed});

  final bool busy;
  final Future<void> Function()? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(vertical: 9),
        minimumSize: Size.zero,
        color: CupertinoColors.systemRed
            .resolveFrom(context)
            .withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(9),
        onPressed: busy ? null : onPressed,
        child: busy
            ? const CupertinoActivityIndicator(radius: 8)
            : Text(
                context.l10n.baota_sslClose,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              ),
      ),
    );
  }
}

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      color: AppColors.separator(context).withValues(alpha: 0.2),
    );
  }
}
