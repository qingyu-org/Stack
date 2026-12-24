import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/router/app_router.dart';
import 'app_update_prompt.dart';

/// 应用启动与回到前台后的更新检查入口。
///
/// 延迟到首屏完成后再请求，避免和启动时的动画、路由初始化争抢；
/// 面板挂在根 Navigator 上，因此深层页面打开时也能正常显示。
/// 自动检查本身有 24 小时节流，重复回到前台不会频繁请求 GitHub。
class AppUpdateGate extends ConsumerStatefulWidget {
  const AppUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate>
    with WidgetsBindingObserver {
  static const _delay = Duration(seconds: 2);

  Timer? _timer;
  bool _isForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _isForeground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _scheduleCheck();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isForeground = true;
      _scheduleCheck();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _isForeground = false;
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _scheduleCheck() {
    if (!mounted || !_isForeground) return;
    _timer?.cancel();
    _timer = Timer(_delay, _check);
  }

  Future<void> _check() async {
    if (!mounted || !_isForeground) return;
    final navigatorContext = rootNavigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) return;
    await runAppUpdateCheck(navigatorContext, ref, manual: false);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
