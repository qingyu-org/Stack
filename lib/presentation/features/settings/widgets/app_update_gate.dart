import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/router/app_router.dart';
import 'app_update_prompt.dart';

/// 应用启动后的更新检查入口。
///
/// 延迟到首屏完成后再请求，避免和启动时的动画、路由初始化争抢；
/// 弹窗挂在根 Navigator 上，因此深层页面打开时也能正常显示。
class AppUpdateGate extends ConsumerStatefulWidget {
  const AppUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  Future<void> _check() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    final navigatorContext = rootNavigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) return;
    await runAppUpdateCheck(navigatorContext, ref, manual: false);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
