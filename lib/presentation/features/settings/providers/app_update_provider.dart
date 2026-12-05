import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/services/app_update_service.dart';

/// GitHub Release 检查服务；测试通过 override 注入本地服务。
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  final service = AppUpdateService();
  ref.onDispose(service.dispose);
  return service;
});
