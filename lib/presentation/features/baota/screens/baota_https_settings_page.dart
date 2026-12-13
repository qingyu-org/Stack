import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_https_api.dart';
import '../../../../data/dto/baota/baota_https_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../widgets/baota_state_views.dart';

/// 全局 HTTPS：严格模式（HSTS）与全站 HTTP → HTTPS 跳转。
class BaotaHttpsSettingsPage extends ConsumerStatefulWidget {
  const BaotaHttpsSettingsPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaHttpsSettingsPage> createState() =>
      _BaotaHttpsSettingsPageState();
}

class _BaotaHttpsSettingsPageState
    extends ConsumerState<BaotaHttpsSettingsPage> {
  BaotaHttpsSettings _settings = const BaotaHttpsSettings();
  bool _loading = true;
  bool _busy = false;
  Object? _error;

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
      final settings = await BaotaHttpsApi(client).getSettings();
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _toggleStrict(bool value) async {
    if (!_settings.strictModeKnown || _busy) return;
    final l10n = context.l10n;
    if (value) {
      final confirmed = await showAppConfirmSheet(
        context,
        title: l10n.baota_httpsMode,
        content: l10n.baota_httpsModeHint,
        icon: TablerIcons.lock,
        confirmText: l10n.common_confirm,
      );
      if (!confirmed || !mounted) return;
    }
    await _apply((api) => api.setStrictMode(value));
  }

  Future<void> _toggleRedirect(bool value) async {
    if (!_settings.globalRedirectKnown) return;
    await _apply((api) => api.setGlobalRedirect(value));
  }

  Future<void> _apply(Future<void> Function(BaotaHttpsApi api) action) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await action(BaotaHttpsApi(client));
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_httpsUpdated);
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_loading) {
      return FrostedScaffold(
        title: l10n.baota_httpsTitle,
        body: const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: PanelListSkeleton(itemCount: 3, itemHeight: 96),
        ),
      );
    }
    if (_error != null) {
      return FrostedScaffold(
        title: l10n.baota_httpsTitle,
        body: BaotaErrorView(error: _error!, onRetry: _load),
      );
    }
    final strictColor = !_settings.strictModeKnown
        ? AppColors.tertiaryLabel(context)
        : _settings.strictMode
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : AppColors.secondaryLabel(context);
    final redirectColor = !_settings.globalRedirectKnown
        ? AppColors.tertiaryLabel(context)
        : _settings.globalRedirect
        ? CupertinoColors.systemGreen.resolveFrom(context)
        : AppColors.secondaryLabel(context);
    return FrostedScaffold(
      title: l10n.baota_httpsTitle,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: _busy ? null : _load,
        child: const Icon(TablerIcons.refresh, size: 20),
      ),
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 6,
          16,
          36,
        ),
        children: [
          PanelListCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: CupertinoColors.systemGreen
                        .resolveFrom(context)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    TablerIcons.shield_lock,
                    size: 23,
                    color: CupertinoColors.systemGreen.resolveFrom(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.baota_httpsDescription,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: AppColors.secondaryLabel(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _StateDot(
                            color: strictColor,
                            text:
                                '${l10n.baota_httpsMode} · '
                                '${!_settings.strictModeKnown ? l10n.common_unknown : _settings.strictMode ? l10n.baota_httpsEnabled : l10n.baota_httpsDisabled}',
                          ),
                          _StateDot(
                            color: redirectColor,
                            text:
                                '${l10n.baota_httpsRedirect} · '
                                '${!_settings.globalRedirectKnown ? l10n.common_unknown : _settings.globalRedirect ? l10n.baota_httpsEnabled : l10n.baota_httpsDisabled}',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          PanelListCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              children: [
                _SwitchRow(
                  icon: TablerIcons.lock,
                  iconColor: _settings.strictModeKnown
                      ? CupertinoColors.systemGreen.resolveFrom(context)
                      : AppColors.tertiaryLabel(context),
                  title: l10n.baota_httpsMode,
                  subtitle: _settings.strictModeKnown
                      ? l10n.baota_httpsModeHint
                      : l10n.baota_httpsStrictUnavailable,
                  value: _settings.strictMode,
                  enabled: !_busy && _settings.strictModeKnown,
                  onChanged: _toggleStrict,
                ),
                Container(
                  height: 0.5,
                  margin: const EdgeInsets.only(left: 52),
                  color: AppColors.separator(context).withValues(alpha: 0.3),
                ),
                _SwitchRow(
                  icon: TablerIcons.arrows_right_left,
                  iconColor: _settings.globalRedirectKnown
                      ? CupertinoColors.activeBlue.resolveFrom(context)
                      : AppColors.tertiaryLabel(context),
                  title: l10n.baota_httpsRedirect,
                  subtitle: _settings.globalRedirectKnown
                      ? l10n.baota_httpsRedirectHint
                      : l10n.baota_httpsRedirectUnavailable,
                  value: _settings.globalRedirect,
                  enabled: !_busy && _settings.globalRedirectKnown,
                  onChanged: _toggleRedirect,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  TablerIcons.info_circle,
                  size: 13,
                  color: AppColors.tertiaryLabel(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.baota_httpsEffectNote,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.45,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StateDot extends StatelessWidget {
  const _StateDot({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 10.5,
              height: 1.3,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
      child: Row(
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          CupertinoSwitch(
            value: value,
            activeTrackColor: CupertinoColors.systemGreen.resolveFrom(context),
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}
