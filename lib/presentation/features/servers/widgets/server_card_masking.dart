import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';

/// 首页卡片里的地址识别与“磨砂隐藏”文本。
///
/// 隐藏时不再把 IP 替换成圆点：圆点会改变文本宽度，切换后标题旁的
/// 版本标签和眼睛按钮会跟着跳动。这里保留原始文本参与排版，只在视觉上
/// 对地址片段做模糊，因此隐藏/显示前后的宽度完全一致。
final _serverAddressPattern = RegExp(
  r'https?://[^\s]+'
  r'|\[[0-9a-fA-F:]+\](?::\d{1,5})?'
  r'|\b(?:\d{1,3}\.){3}\d{1,3}\b(?::\d{1,5})?'
  r'|\b(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}\b(?::\d{1,5})?'
  r'|\blocalhost\b(?::\d{1,5})?',
  caseSensitive: false,
);

/// 文本中是否包含 IP、域名或 URL。
///
/// 标题是用户自定义名称时不应被隐藏；只有真正带地址的文本才显示眼睛
/// 按钮，也才需要做磨砂处理。
bool containsServerAddress(String text) {
  return _serverAddressPattern.hasMatch(text);
}

/// 只模糊文本中的地址片段，版本号、系统名等其余内容保持清晰。
///
/// 隐藏状态使用 [Text.rich] + [WidgetSpan] 渲染，地址片段被
/// [ui.ImageFilter.blur] 包裹；可见状态直接返回普通 [Text]。两种状态
/// 使用同一段文本排版，卡片宽度不会因为切换而改变。
class MaskedAddressText extends StatelessWidget {
  const MaskedAddressText({
    super.key,
    required this.text,
    required this.hidden,
    this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
  });

  final String text;
  final bool hidden;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    if (!hidden || !containsServerAddress(text)) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
        style: style,
      );
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _serverAddressPattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 4.5, sigmaY: 4.5),
            child: Text(
              match.group(0)!,
              maxLines: 1,
              softWrap: false,
              style: style,
            ),
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
