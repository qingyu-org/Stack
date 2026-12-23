import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/utils/app_haptics.dart';
import '../../../common/components/frosted_action_button.dart';

/// 首页每张卡片自己的 IP 可见性；默认隐藏，切换只在本次运行内保留。
final serverIpVisibleProvider = StateProvider.family<bool, int>(
  (ref, serverId) => false,
);

/// 首页右上角的全局 IP 可见性开关；默认隐藏，切换只在本次运行内保留。
final serverIpVisibleAllProvider = StateProvider<bool>((ref) => false);

final _ipv4 = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b');
final _ipv6 = RegExp(r'((?:[0-9a-fA-F]{0,4}:){2,}[0-9a-fA-F]{0,4})');

String maskServerIp(String text) {
  return text.replaceAll(_ipv4, '•••.•••.•••.•••').replaceAllMapped(_ipv6, (
    match,
  ) {
    final value = match.group(0) ?? '';
    // 只有包含冒号且长度足够的内容才按 IPv6 处理，避免误伤时间等文本。
    return value.length >= 4 && value.contains(':') ? '••••:••••:••••' : value;
  });
}

/// 隐藏包含端口/IPv6 方括号的完整服务器地址，用于详情页标题。
String maskServerAddress(String text) {
  final masked = text
      .replaceAll(
        RegExp(r'\[[0-9a-fA-F:]+\](?::\d{1,5})?'),
        '••••:••••:••••',
      )
      .replaceAll(
        RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b(?::\d{1,5})?'),
        '•••.•••.•••.•••',
      );
  return masked;
}

class ServerIpVisibilityButton extends ConsumerWidget {
  const ServerIpVisibilityButton({
    super.key,
    required this.serverId,
    this.size = 16,
    this.semanticLabel,
  });

  final int serverId;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(serverIpVisibleProvider(serverId));
    return Semantics(
      button: true,
      label: semanticLabel,
      child: CupertinoButton(
        padding: const EdgeInsets.all(8),
        minimumSize: Size.zero,
        onPressed: () {
          AppHaptics.selectionClick();
          ref.read(serverIpVisibleProvider(serverId).notifier).state = !visible;
        },
        child: Icon(
          visible ? TablerIcons.eye : TablerIcons.eye_off,
          size: size,
          color: CupertinoColors.secondaryLabel.resolveFrom(context),
        ),
      ),
    );
  }
}

/// 首页右上角、加号左侧的全局 IP 显示/隐藏按钮。
class ServerIpVisibilityHeaderButton extends ConsumerWidget {
  const ServerIpVisibilityHeaderButton({
    super.key,
    this.isDark = false,
    this.isOverlapping = false,
  });

  final bool isDark;
  final bool isOverlapping;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(serverIpVisibleAllProvider);
    final l10n = context.l10n;
    return Semantics(
      button: true,
      label: visible ? l10n.servers_hideIp : l10n.servers_showIp,
      child: FrostedActionButton(
        text: '',
        icon: visible ? TablerIcons.eye : TablerIcons.eye_off,
        isDark: isDark,
        isOverlapping: isOverlapping,
        onTap: () {
          AppHaptics.selectionClick();
          ref.read(serverIpVisibleAllProvider.notifier).state = !visible;
        },
      ),
    );
  }
}
