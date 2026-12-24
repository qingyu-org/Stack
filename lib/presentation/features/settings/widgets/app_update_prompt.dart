import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/platform/app_platform.dart';
import '../../../../core/storage/storage_service.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../common/app_toast.dart';
import '../providers/app_update_provider.dart';
import 'app_update_sheet.dart';

const _lastCheckKey = 'app_update_last_check_at';
const _notifiedVersionKey = 'app_update_notified_version';
const _checkInterval = Duration(hours: 24);

Future<void>? _inFlight;

/// 检查应用更新并在有新版时展示更新面板。
///
/// [manual] 为 `false` 时用于启动/回到前台检查：24 小时内不重复请求，且同一
/// 版本只提示一次；手动检查总是重新请求并给出「已是最新版本」的反馈。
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

  final checking = ref.read(appUpdateCheckingProvider.notifier);
  checking.state = checking.state + 1;
  String currentVersion;
  AppUpdateInfo? update;
  try {
    currentVersion = (await PackageInfo.fromPlatform()).version.trim();
    if (currentVersion.isEmpty) {
      throw const AppUpdateException('版本号为空');
    }
    update = await ref
        .read(appUpdateServiceProvider)
        .checkForUpdate(currentVersion: currentVersion);
  } catch (error) {
    if (manual && context.mounted) {
      showAppErrorToast(
        context.l10n.update_checkFailed,
        description: _errorDescription(error),
      );
    }
    return;
  } finally {
    checking.state = (checking.state - 1).clamp(0, 1 << 30);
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

  await showAppUpdateDialog(
    context,
    update: update,
    currentVersion: currentVersion,
  );
  if (!context.mounted) return;
  // 用户选择「稍后」也记录版本，避免每次启动重复弹窗；新版本会再次提示。
  await storage.setString(_notifiedVersionKey, update.version.full);
}

String _errorDescription(Object error) {
  if (error is AppUpdateException) return error.message;
  return '$error';
}

/// 显示更新面板；支持应用内下载安装，其他平台回退到发布页。
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateInfo update,
  required String currentVersion,
}) {
  return showAppUpdateSheet(
    context,
    update: update,
    currentVersion: currentVersion,
  );
}
