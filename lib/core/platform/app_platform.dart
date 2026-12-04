import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Platform checks that also cover the OpenHarmony Flutter fork.
///
/// `TargetPlatform.ohos` only exists in the OHOS Flutter SDK, so referencing
/// the enum value directly would break normal Android/iOS builds. The enum
/// name and `Platform.operatingSystem` are available on both SDKs.
abstract final class AppPlatform {
  static bool get isOhos {
    if (kIsWeb) return false;
    return Platform.operatingSystem == 'ohos' ||
        defaultTargetPlatform.name == 'ohos';
  }

  static bool get isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
}
