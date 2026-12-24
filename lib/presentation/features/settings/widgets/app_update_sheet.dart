import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/cupertino.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/localization/generated/app_localizations.dart';
import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format_utils.dart';
import '../../../../data/services/app_update_downloader.dart';
import '../../../../data/services/app_update_platform.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../providers/app_update_provider.dart';

const _releasesPageUrl = 'https://github.com/qingyu-org/Stack/releases';

/// 展示更新详情，并在支持安装的平台上完成应用内下载与安装。
Future<void> showAppUpdateSheet(
  BuildContext context, {
  required AppUpdateInfo update,
  required String currentVersion,
}) {
  return showActionSheet<void>(
    context: context,
    enableDrag: false,
    useRootNavigator: true,
    builder: (_) =>
        AppUpdateSheet(update: update, currentVersion: currentVersion),
  );
}

enum _UpdateStage {
  available,
  downloading,
  installing,
  permissionRequired,
  error,
}

enum _UpdateErrorKind { download, install, openRelease }

class AppUpdateSheet extends ConsumerStatefulWidget {
  const AppUpdateSheet({
    super.key,
    required this.update,
    required this.currentVersion,
  });

  final AppUpdateInfo update;
  final String currentVersion;

  @override
  ConsumerState<AppUpdateSheet> createState() => _AppUpdateSheetState();
}

class _AppUpdateSheetState extends ConsumerState<AppUpdateSheet>
    with WidgetsBindingObserver {
  _UpdateStage _stage = _UpdateStage.available;
  _UpdateErrorKind? _errorKind;
  String _errorDetail = '';
  AppUpdateAsset? _asset;
  bool _resolvingAsset = true;
  bool _openingRelease = false;
  CancelToken? _cancelToken;
  String? _apkPath;
  int _received = 0;
  int _total = 0;
  bool _waitingPermissionReturn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final platform = ref.read(appUpdatePlatformProvider);
    if (!platform.supportsInAppUpdate) {
      _resolvingAsset = false;
    } else {
      _resolveAsset(platform);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelToken?.cancel('disposed');
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waitingPermissionReturn) {
      _waitingPermissionReturn = false;
      if (_stage == _UpdateStage.permissionRequired) {
        _install();
      }
    }
  }

  Future<void> _resolveAsset(AppUpdatePlatform platform) async {
    String? abi;
    try {
      abi = await platform.currentAbi();
    } catch (_) {
      abi = null;
    }
    if (!mounted) return;
    setState(() {
      _asset = selectAndroidUpdateAsset(widget.update.assets, abi: abi);
      _resolvingAsset = false;
    });
  }

  bool get _hasInAppAsset =>
      _asset != null && ref.read(appUpdatePlatformProvider).supportsInAppUpdate;

  String _errorTitle(BuildContext context) {
    final l10n = context.l10n;
    return switch (_errorKind) {
      _UpdateErrorKind.download => l10n.update_downloadFailed,
      _UpdateErrorKind.install => l10n.update_installFailed,
      _ => l10n.update_openFailed,
    };
  }

  String _describeError(Object error) {
    if (error is AppUpdateInstallException) return error.message;
    if (error is AppUpdateDownloadException) return error.message;
    if (error is AppUpdateInvalidPackageException) {
      return context.l10n.update_invalidPackage;
    }
    return '$error';
  }

  Future<void> _onPrimary() async {
    if (_resolvingAsset || _openingRelease) return;
    if (_hasInAppAsset) {
      await _startDownload();
    } else {
      await _openRelease();
    }
  }

  Future<void> _openRelease() async {
    if (_openingRelease) return;
    setState(() => _openingRelease = true);
    final parsed = Uri.tryParse(widget.update.releaseUrl);
    final target = parsed == null || widget.update.releaseUrl.isEmpty
        ? Uri.parse(_releasesPageUrl)
        : parsed;
    var launched = false;
    try {
      launched = await launchUrl(target, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!mounted) return;
    setState(() => _openingRelease = false);
    if (launched) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _stage = _UpdateStage.error;
      _errorKind = _UpdateErrorKind.openRelease;
      _errorDetail = '';
    });
  }

  Future<void> _startDownload() async {
    final asset = _asset;
    if (asset == null) return;
    final token = CancelToken();
    setState(() {
      _stage = _UpdateStage.downloading;
      _cancelToken = token;
      _received = 0;
      _total = asset.size;
      _errorKind = null;
      _errorDetail = '';
    });
    final downloader = ref.read(appUpdateDownloaderProvider);
    try {
      final path = await downloader.prepareDownloadPath(asset);
      if (!mounted) return;
      _apkPath = path;
      await downloader.download(
        asset: asset,
        savePath: path,
        cancelToken: token,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            if (total > 0) _total = total;
          });
        },
      );
      if (!mounted) return;
      if (identical(_cancelToken, token)) _cancelToken = null;
      await _install();
    } on AppUpdateCancelled {
      if (!mounted) return;
      if (identical(_cancelToken, token)) _cancelToken = null;
      setState(() {
        _stage = _UpdateStage.available;
        _received = 0;
      });
    } on AppUpdateInvalidPackageException {
      if (!mounted) return;
      if (identical(_cancelToken, token)) _cancelToken = null;
      setState(() {
        _stage = _UpdateStage.error;
        _errorKind = _UpdateErrorKind.download;
        _errorDetail = context.l10n.update_invalidPackage;
      });
    } catch (error) {
      if (!mounted) return;
      if (identical(_cancelToken, token)) _cancelToken = null;
      setState(() {
        _stage = _UpdateStage.error;
        _errorKind = _UpdateErrorKind.download;
        _errorDetail = _describeError(error);
      });
    }
  }

  void _cancelDownload() {
    _cancelToken?.cancel('cancelled');
  }

  Future<void> _install() async {
    final path = _apkPath;
    if (path == null) return;
    setState(() {
      _stage = _UpdateStage.installing;
      _errorKind = null;
      _errorDetail = '';
    });
    try {
      final result = await ref.read(appUpdatePlatformProvider).installApk(path);
      if (!mounted) return;
      if (result == AppUpdateInstallOutcome.started) {
        Navigator.of(context).pop();
        return;
      }
      setState(() => _stage = _UpdateStage.permissionRequired);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = _UpdateStage.error;
        _errorKind = _UpdateErrorKind.install;
        _errorDetail = _describeError(error);
      });
    }
  }

  Future<void> _openInstallSettings() async {
    _waitingPermissionReturn = true;
    try {
      await ref.read(appUpdatePlatformProvider).openInstallSettings();
    } catch (error) {
      _waitingPermissionReturn = false;
      if (!mounted) return;
      setState(() {
        _stage = _UpdateStage.error;
        _errorKind = _UpdateErrorKind.install;
        _errorDetail = _describeError(error);
      });
    }
  }

  Future<void> _retry() async {
    final kind = _errorKind;
    if (kind == _UpdateErrorKind.download) {
      await _startDownload();
    } else if (kind == _UpdateErrorKind.install) {
      await _install();
    } else {
      await _openRelease();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final platform = ref.read(appUpdatePlatformProvider);
    final hasInAppAsset = platform.supportsInAppUpdate && _asset != null;
    final subtitle = widget.update.title.isEmpty
        ? widget.update.version.full
        : widget.update.title;
    final title = switch (_stage) {
      _UpdateStage.available => l10n.update_newVersionTitle,
      _UpdateStage.downloading => l10n.update_downloadingTitle,
      _UpdateStage.installing => l10n.update_installing,
      _UpdateStage.permissionRequired => l10n.update_installPermissionTitle,
      _UpdateStage.error => _errorTitle(context),
    };
    final headerIcon = switch (_stage) {
      _UpdateStage.available => TablerIcons.download,
      _UpdateStage.downloading => TablerIcons.cloud_download,
      _UpdateStage.installing => TablerIcons.seeding,
      _UpdateStage.permissionRequired => TablerIcons.shield_lock,
      _UpdateStage.error => TablerIcons.alert_triangle,
    };
    final accent = switch (_stage) {
      _UpdateStage.error => CupertinoColors.systemRed.resolveFrom(context),
      _UpdateStage.permissionRequired =>
        CupertinoColors.systemOrange.resolveFrom(context),
      _ => CupertinoColors.activeBlue.resolveFrom(context),
    };
    return PopScope(
      canPop:
          _stage != _UpdateStage.downloading &&
          _stage != _UpdateStage.installing,
      child: ActionSheetScaffold(
        isAdaptive: true,
        isFloating: true,
        maxHeightFactor: 0.88,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SheetHeader(
              icon: headerIcon,
              accent: accent,
              title: title,
              subtitle: subtitle,
            ),
            const SizedBox(height: 14),
            ..._buildStageContent(context, l10n, platform, hasInAppAsset),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildStageContent(
    BuildContext context,
    AppLocalizations l10n,
    AppUpdatePlatform platform,
    bool hasInAppAsset,
  ) {
    switch (_stage) {
      case _UpdateStage.available:
        return [
          _VersionTransitionCard(
            update: widget.update,
            currentVersion: widget.currentVersion,
          ),
          if (widget.update.prerelease) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: _PrereleaseBadge(label: l10n.update_prerelease),
            ),
          ],
          if (widget.update.notes.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              l10n.update_notes,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.secondaryLabel(context),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.tertiaryBackground(
                  context,
                ).withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: MarkdownBody(
                data: widget.update.notes,
                selectable: false,
                styleSheet: _markdownStyle(context),
                onTapLink: (text, href, title) {
                  final uri = href == null ? null : Uri.tryParse(href);
                  if (uri != null) {
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
              ),
            ),
          ],
          const SizedBox(height: 14),
          _UpdateHint(
            icon: _resolvingAsset || hasInAppAsset
                ? TablerIcons.device_mobile
                : platform.supportsInAppUpdate
                ? TablerIcons.alert_circle
                : TablerIcons.browser,
            text: _hintText(l10n, platform, hasInAppAsset),
          ),
          const SizedBox(height: 16),
          _ActionRow(
            secondary: _SheetButton(
              label: l10n.update_later,
              filled: false,
              onTap: () => Navigator.of(context).pop(),
            ),
            primary: _SheetButton(
              label: hasInAppAsset ? l10n.update_now : l10n.update_download,
              filled: true,
              loading: _resolvingAsset || _openingRelease,
              enabled: !_resolvingAsset && !_openingRelease,
              onTap: _onPrimary,
            ),
          ),
          if (hasInAppAsset) ...[
            const SizedBox(height: 4),
            Center(
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                minimumSize: Size.zero,
                onPressed: _openingRelease ? null : _openRelease,
                child: Text(
                  l10n.update_viewRelease,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: CupertinoColors.activeBlue.resolveFrom(context),
                  ),
                ),
              ),
            ),
          ],
        ];
      case _UpdateStage.downloading:
        final fraction = _total > 0
            ? (_received / _total).clamp(0.0, 1.0).toDouble()
            : 0.0;
        final percent = _total > 0 ? '${(fraction * 100).round()}%' : '—';
        final bytesText = _total > 0
            ? '${formatBytes(_received)} / ${formatBytes(_total)}'
            : formatBytes(_received);
        return [
          _VersionTransitionCard(
            update: widget.update,
            currentVersion: widget.currentVersion,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                percent,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.label(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              Text(
                bytesText,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.secondaryLabel(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _DownloadProgressBar(fraction: fraction, indeterminate: _total <= 0),
          const SizedBox(height: 10),
          Text(
            l10n.update_downloadingSubtitle,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 16),
          _SheetButton(
            label: l10n.update_cancelDownload,
            filled: false,
            onTap: _cancelDownload,
          ),
        ];
      case _UpdateStage.installing:
        return [
          const SizedBox(height: 20),
          Center(
            child: CupertinoActivityIndicator(
              radius: 14,
              color: CupertinoColors.activeBlue.resolveFrom(context),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            l10n.update_installing,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const SizedBox(height: 8),
        ];
      case _UpdateStage.permissionRequired:
        return [
          _UpdateHint(
            icon: TablerIcons.lock,
            text: l10n.update_installPermissionHint,
          ),
          const SizedBox(height: 16),
          _ActionRow(
            secondary: _SheetButton(
              label: l10n.update_later,
              filled: false,
              onTap: () => Navigator.of(context).pop(),
            ),
            primary: _SheetButton(
              label: l10n.update_openSettings,
              filled: true,
              onTap: _openInstallSettings,
            ),
          ),
        ];
      case _UpdateStage.error:
        return [
          if (_errorDetail.isNotEmpty) ...[
            _UpdateHint(
              icon: TablerIcons.alert_circle,
              text: _errorDetail,
              error: true,
            ),
            const SizedBox(height: 16),
          ],
          _ActionRow(
            secondary: _SheetButton(
              label: l10n.update_later,
              filled: false,
              onTap: () => Navigator.of(context).pop(),
            ),
            primary: _SheetButton(
              label: l10n.common_retry,
              filled: true,
              onTap: _retry,
            ),
          ),
        ];
    }
  }

  String _hintText(
    AppLocalizations l10n,
    AppUpdatePlatform platform,
    bool hasInAppAsset,
  ) {
    if (_resolvingAsset) return l10n.update_inAppHint;
    if (hasInAppAsset) {
      final size = _asset?.size ?? 0;
      if (size > 0) {
        return '${l10n.update_inAppHint} · ${l10n.update_packageSize(formatBytes(size))}';
      }
      return l10n.update_inAppHint;
    }
    if (platform.supportsInAppUpdate) {
      return l10n.update_assetUnavailable;
    }
    return l10n.update_externalHint;
  }

  MarkdownStyleSheet _markdownStyle(BuildContext context) {
    final label = AppColors.label(context);
    return MarkdownStyleSheet(
      p: TextStyle(fontSize: 12, height: 1.45, color: label),
      h1: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: label),
      h2: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: label),
      h3: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: label),
      listBullet: TextStyle(fontSize: 12, height: 1.45, color: label),
      code: TextStyle(
        fontSize: 11.5,
        fontFamily: 'monospace',
        backgroundColor: AppColors.secondaryBackground(context),
      ),
      codeblockDecoration: BoxDecoration(
        color: AppColors.secondaryBackground(context),
        borderRadius: BorderRadius.circular(8),
      ),
      blockSpacing: 8,
      a: TextStyle(
        color: CupertinoColors.activeBlue.resolveFrom(context),
        decoration: TextDecoration.underline,
      ),
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, size: 21, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: AppColors.label(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VersionTransitionCard extends StatelessWidget {
  const _VersionTransitionCard({
    required this.update,
    required this.currentVersion,
  });

  final AppUpdateInfo update;
  final String currentVersion;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.tertiaryBackground(context).withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: _VersionColumn(
              label: l10n.update_currentVersion,
              value: currentVersion,
            ),
          ),
          Icon(
            TablerIcons.arrow_right,
            size: 16,
            color: AppColors.tertiaryLabel(context),
          ),
          Expanded(
            child: _VersionColumn(
              label: l10n.update_latestVersion,
              value: update.version.full,
              alignEnd: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _VersionColumn extends StatelessWidget {
  const _VersionColumn({
    required this.label,
    required this.value,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.label(context),
          ),
        ),
      ],
    );
  }
}

class _PrereleaseBadge extends StatelessWidget {
  const _PrereleaseBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final color = CupertinoColors.systemOrange.resolveFrom(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _UpdateHint extends StatelessWidget {
  const _UpdateHint({
    required this.icon,
    required this.text,
    this.error = false,
  });

  final IconData icon;
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final color = error
        ? CupertinoColors.systemRed.resolveFrom(context)
        : AppColors.secondaryLabel(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color:
            (error
                    ? CupertinoColors.systemRed.resolveFrom(context)
                    : AppColors.tertiaryBackground(context))
                .withValues(alpha: error ? 0.08 : 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, height: 1.4, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadProgressBar extends StatelessWidget {
  const _DownloadProgressBar({
    required this.fraction,
    required this.indeterminate,
  });

  final double fraction;
  final bool indeterminate;

  @override
  Widget build(BuildContext context) {
    final track = AppColors.tertiaryBackground(context).withValues(alpha: 0.75);
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: Container(
        height: 9,
        color: track,
        alignment: Alignment.centerLeft,
        child: indeterminate
            ? const SizedBox.shrink()
            : FractionallySizedBox(
                widthFactor: fraction,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    gradient: LinearGradient(
                      colors: [
                        accent,
                        CupertinoColors.systemTeal.resolveFrom(context),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.secondary, required this.primary});

  final Widget secondary;
  final Widget primary;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: secondary),
        const SizedBox(width: 10),
        Expanded(child: primary),
      ],
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.filled,
    required this.onTap,
    this.enabled = true,
    this.loading = false,
  });

  final String label;
  final bool filled;
  final VoidCallback onTap;
  final bool enabled;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    final content = loading
        ? SizedBox(
            width: 16,
            height: 16,
            child: CupertinoActivityIndicator(
              radius: 7,
              color: filled ? CupertinoColors.white : accent,
            ),
          )
        : Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: filled ? CupertinoColors.white : AppColors.label(context),
            ),
          );
    if (filled) {
      return CupertinoButton(
        padding: const EdgeInsets.symmetric(vertical: 11),
        minimumSize: Size.zero,
        color: accent,
        disabledColor: accent.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(11),
        onPressed: enabled && !loading ? onTap : null,
        child: content,
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: AppColors.tertiaryBackground(context).withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.6,
        ),
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(vertical: 11),
        minimumSize: Size.zero,
        borderRadius: BorderRadius.circular(11),
        onPressed: enabled && !loading ? onTap : null,
        child: content,
      ),
    );
  }
}
