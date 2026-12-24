import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/services/app_update_downloader.dart';
import '../../../../data/services/app_update_platform.dart';
import '../../../../data/services/app_update_service.dart';

/// GitHub Release 检查服务；测试通过 override 注入本地服务。
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  final service = AppUpdateService();
  ref.onDispose(service.dispose);
  return service;
});

/// 应用内更新安装包下载器。
final appUpdateDownloaderProvider = Provider<AppUpdateDownloader>((ref) {
  final downloader = DioAppUpdateDownloader();
  ref.onDispose(downloader.dispose);
  return downloader;
});

/// 平台安装能力；测试通过 override 模拟 Android 安装流程。
final appUpdatePlatformProvider = Provider<AppUpdatePlatform>(
  (ref) => const MethodChannelAppUpdatePlatform(),
);

/// 正在进行更新检查的调用数；设置页据此展示加载状态并避免重复点击。
final appUpdateCheckingProvider = StateProvider<int>((ref) => 0);
