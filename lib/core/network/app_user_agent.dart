import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

import '../platform/app_platform.dart';

class AppUserAgent {
  AppUserAgent._();

  static const productToken = 'FeatherStack';
  static const widgetProductToken = 'FeatherStack-Widget';
  static const displayName = 'FeatherStack';
  static const _fallbackVersion = '1.0.0';

  static Future<String>? _cached;
  static Future<String>? _widgetCached;

  static Future<String> get value =>
      _cached ??= _build(productToken: productToken);

  static Future<String> get widgetValue => _widgetCached ??= _build(
    productToken: widgetProductToken,
    platformLabel: 'iOS Widget',
  );

  static Future<String> _build({
    required String productToken,
    String? platformLabel,
  }) async {
    final version = await _version();
    final platform = platformLabel ?? _platformLabel();
    final osVersion = commentValue(Platform.operatingSystemVersion);

    return '$productToken/$version ($platform; $osVersion)';
  }

  static Future<String> _version() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final version = _productValue(info.version);
      final buildNumber = _productValue(info.buildNumber);
      if (version.isEmpty) return _fallbackVersion;
      if (buildNumber.isEmpty) return version;
      return '$version+$buildNumber';
    } catch (_) {
      return _fallbackVersion;
    }
  }

  static String _platformLabel() {
    if (AppPlatform.isOhos) return 'HarmonyOS';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isIOS) return 'iOS';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isLinux) return 'Linux';
    if (Platform.isFuchsia) return 'Fuchsia';
    return 'Unknown';
  }

  static String _productValue(String value) {
    return value.trim().replaceAll(RegExp(r'[^A-Za-z0-9._+-]'), '_');
  }

  static String commentValue(String value) {
    // HTTP header 只接受可打印 ASCII；Windows 的 OS 版本会带本地化名称和引号
    // （例如 "Windows 11 家庭版 中文版"），直接发送会让 HttpClient 抛
    // FormatException，导致面板请求全部失败。
    final normalized = value
        .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ')
        .replaceAll(RegExp(r'[\r\n()"\\]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return normalized.isEmpty ? 'Unknown OS' : normalized;
  }
}
