import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// 调起系统安装程序的结果。
enum AppUpdateInstallOutcome {
  /// 系统安装界面已打开，应用可以收起更新面板。
  started,

  /// 当前应用尚未获得「安装未知应用」权限，需要用户前往系统设置授权。
  permissionRequired,
}

class AppUpdateInstallException implements Exception {
  const AppUpdateInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 应用内更新需要的平台能力：读取 ABI 与调起 APK 安装程序。
///
/// 目前仅 Android 支持应用内安装；iOS 等平台继续回退到发布页。
abstract class AppUpdatePlatform {
  bool get supportsInAppUpdate;

  /// 当前设备的首选 ABI，例如 `arm64-v8a`；不支持时返回 `null`。
  Future<String?> currentAbi();

  /// 打开系统安装程序；未授权时返回 [AppUpdateInstallOutcome.permissionRequired]，
  /// 不主动跳转设置页，交由界面决定何时打开。
  Future<AppUpdateInstallOutcome> installApk(String path);

  Future<void> openInstallSettings();
}

class MethodChannelAppUpdatePlatform implements AppUpdatePlatform {
  const MethodChannelAppUpdatePlatform();

  static const _channel = MethodChannel('featherstack/app_update');

  @override
  bool get supportsInAppUpdate => !kIsWeb && Platform.isAndroid;

  @override
  Future<String?> currentAbi() async {
    if (!supportsInAppUpdate) return null;
    try {
      final value = await _channel.invokeMethod<String>('getAbi');
      final trimmed = value?.trim() ?? '';
      return trimmed.isEmpty ? null : trimmed;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<AppUpdateInstallOutcome> installApk(String path) async {
    if (!supportsInAppUpdate) {
      throw const AppUpdateInstallException('当前平台不支持应用内安装');
    }
    try {
      final result = await _channel.invokeMethod<String>('installApk', {
        'path': path,
      });
      return switch (result) {
        'started' => AppUpdateInstallOutcome.started,
        'permission_required' => AppUpdateInstallOutcome.permissionRequired,
        _ => throw const AppUpdateInstallException('系统安装程序返回了未知结果'),
      };
    } on MissingPluginException {
      throw const AppUpdateInstallException('系统安装组件不可用');
    } on PlatformException catch (error) {
      throw AppUpdateInstallException(error.message ?? '无法调起系统安装程序');
    }
  }

  @override
  Future<void> openInstallSettings() async {
    if (!supportsInAppUpdate) return;
    try {
      await _channel.invokeMethod<void>('openInstallSettings');
    } on MissingPluginException {
      throw const AppUpdateInstallException('无法打开系统设置');
    } on PlatformException catch (error) {
      throw AppUpdateInstallException(error.message ?? '无法打开系统设置');
    }
  }
}
