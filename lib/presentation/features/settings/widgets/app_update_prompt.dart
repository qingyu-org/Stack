import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/platform/app_platform.dart';
import '../../../../core/storage/storage_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/frosted_dialog.dart';
import '../providers/app_update_provider.dart';

const _lastCheckKey = 'app_update_last_check_at';
const _notifiedVersionKey = 'app_update_notified_version';
const _checkInterval = Duration(hours: 24);
const _releasesPage = 'https://github.com/qingyu-org/Stack/releases';

Future<void>? _inFlight;

/// 检查应用更新并在有新版时弹窗。
///
/// [manual] 为 `false` 时用于启动检查：24 小时内不重复请求，且同一版本
/// 只提示一次；手动检查总是重新请求并给出「已是最新版本」的反馈。
Future<void> runAppUpdateCheck(
  BuildContext context,
  WidgetRef ref, {
  required bool manual,
}) {
  final existing = _inFlight;
  if (existing != null) return existing;
  final future = _runCheck(context, ref, manual: manual);
  _inFlight = future;
  return future.whenComplete(() {
    if (identical(_inFlight, future)) _inFlight = null;
  });
}

Future<void> _runCheck(
  BuildContext context,
  WidgetRef ref, {
  required bool manual,
}) async {
  // HarmonyOS 的包版本号与 GitHub Releases 的语义化版本不一致，
  // 且 Release 产物不包含 HAP，因此鸿蒙端不参与更新检查。
  if (AppPlatform.isOhos) return;

  final storage = ref.read(storageServiceProvider);
  final now = DateTime.now();
  if (!manual) {
    final lastCheck = DateTime.tryParse(storage.getString(_lastCheckKey) ?? '');
    if (lastCheck != null && now.difference(lastCheck) < _checkInterval) {
      return;
    }
  }

  String currentVersion;
  try {
    currentVersion = (await PackageInfo.fromPlatform()).version.trim();
    if (currentVersion.isEmpty) {
      throw const AppUpdateException('版本号为空');
    }
  } catch (error) {
    if (manual && context.mounted) {
      showAppErrorToast(context.l10n.update_checkFailed, description: '$error');
    }
    return;
  }

  AppUpdateInfo? update;
  try {
    update = await ref
        .read(appUpdateServiceProvider)
        .checkForUpdate(currentVersion: currentVersion);
  } catch (error) {
    if (manual && context.mounted) {
      showAppErrorToast(context.l10n.update_checkFailed, description: '$error');
    }
    return;
  }
  await storage.setString(_lastCheckKey, now.toUtc().toIso8601String());
  if (!context.mounted) return;

  if (update == null) {
    if (manual) showAppSuccessToast(context.l10n.update_upToDate);
    return;
  }
  if (!manual &&
      storage.getString(_notifiedVersionKey) == update.version.full) {
    return;
  }

  final download = await showAppUpdateDialog(
    context,
    update: update,
    currentVersion: currentVersion,
  );
  if (!context.mounted) return;
  // 用户选择「稍后」也记录版本，避免每次启动重复弹窗；新版本会再次提示。
  await storage.setString(_notifiedVersionKey, update.version.full);
  if (!download) return;

  final uri = Uri.tryParse(update.releaseUrl);
  final target = uri == null || update.releaseUrl.isEmpty
      ? Uri.parse(_releasesPage)
      : uri;
  final launched = await launchUrl(
    target,
    mode: LaunchMode.externalApplication,
  );
  if (!launched && context.mounted) {
    showAppErrorToast(context.l10n.update_openFailed);
  }
}

/// 显示更新弹窗；返回 `true` 表示用户选择前往下载。
Future<bool> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateInfo update,
  required String currentVersion,
}) async {
  final l10n = context.l10n;
  final result = await showCupertinoDialog<bool>(
    context: context,
    builder: (dialogContext) => FrostedDialog(
      title: l10n.update_newVersionTitle,
      subtitle: update.title.isEmpty ? update.version.full : update.title,
      icon: TablerIcons.download,
      cancelText: l10n.update_later,
      confirmText: l10n.update_download,
      onCancel: () => Navigator.of(dialogContext).pop(false),
      onConfirm: () => Navigator.of(dialogContext).pop(true),
      child: _UpdateBody(update: update, currentVersion: currentVersion),
    ),
  );
  return result ?? false;
}

class _UpdateBody extends StatelessWidget {
  const _UpdateBody({required this.update, required this.currentVersion});

  final AppUpdateInfo update;
  final String currentVersion;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
        ),
        if (update.prerelease) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: CupertinoColors.systemOrange
                    .resolveFrom(context)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                l10n.update_prerelease,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: CupertinoColors.systemOrange.resolveFrom(context),
                ),
              ),
            ),
          ),
        ],
        if (update.notes.isNotEmpty) ...[
          const SizedBox(height: 12),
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
            constraints: const BoxConstraints(maxHeight: 170),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(
                context,
              ).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: SingleChildScrollView(
              child: Text(
                update.notes,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: AppColors.label(context),
                ),
              ),
            ),
          ),
        ],
      ],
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
