import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show LinearProgressIndicator;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/l10n_x.dart';
import '../../../core/platform/app_platform.dart';
import '../../../core/theme/app_theme.dart';
import '../app_toast.dart';
import 'frosted_header.dart';

/// 应用内网页浏览器，适合打开服务器上的管理控制台。
class InAppBrowserPage extends StatefulWidget {
  const InAppBrowserPage({
    super.key,
    required this.title,
    required this.initialUrl,
  });

  final String title;
  final Uri initialUrl;

  @override
  State<InAppBrowserPage> createState() => _InAppBrowserPageState();
}

class _InAppBrowserPageState extends State<InAppBrowserPage> {
  InAppWebViewController? _controller;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    // OHOS 没有 flutter_inappwebview 实现，构造 InAppWebView 会因平台
    // 实例为空而崩溃；这里直接改用系统浏览器打开。
    if (AppPlatform.isOhos) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openExternally());
    }
  }

  Future<void> _openExternally() async {
    final opened = await launchUrl(
      widget.initialUrl,
      mode: LaunchMode.externalApplication,
    );
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).maybePop();
    } else {
      showAppErrorToast(context.l10n.baota_siteOpenFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + FrostedHeader.headerHeight;
    if (AppPlatform.isOhos) {
      return _UnsupportedWebViewPage(
        title: widget.title,
        initialUrl: widget.initialUrl,
      );
    }
    return CupertinoPageScaffold(
      backgroundColor: AppColors.background(context),
      child: Stack(
        children: [
          Positioned.fill(
            top: top,
            child: InAppWebView(
              initialUrlRequest: URLRequest(
                url: WebUri(widget.initialUrl.toString()),
              ),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                allowsInlineMediaPlayback: true,
                mediaPlaybackRequiresUserGesture: true,
                transparentBackground: false,
              ),
              onWebViewCreated: (controller) => _controller = controller,
              onProgressChanged: (_, progress) {
                if (mounted) setState(() => _progress = progress / 100);
              },
              onReceivedError: (_, request, error) {
                if (request.isForMainFrame != true || !mounted) return;
                showAppErrorToast(
                  context.l10n.databases_webPageLoadFailed,
                  description: error.description,
                );
              },
            ),
          ),
          if (_progress < 1)
            Positioned(
              top: top,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                value: _progress,
                minHeight: 2,
                color: CupertinoColors.activeBlue,
                backgroundColor: CupertinoColors.transparent,
              ),
            ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FrostedHeader(
              title: widget.title,
              onBack: () => Navigator.of(context).maybePop(),
              isOverlapping: true,
              trailingBuilder: (_, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.all(6),
                    minimumSize: const Size.square(32),
                    onPressed: () => _controller?.reload(),
                    child: const Icon(TablerIcons.refresh, size: 19),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.all(6),
                    minimumSize: const Size.square(32),
                    onPressed: () => launchUrl(
                      widget.initialUrl,
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Icon(TablerIcons.external_link, size: 19),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// OHOS 上无法创建 InAppWebView 时的降级页，引导用户到系统浏览器打开。
class _UnsupportedWebViewPage extends StatelessWidget {
  const _UnsupportedWebViewPage({
    required this.title,
    required this.initialUrl,
  });

  final String title;
  final Uri initialUrl;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + FrostedHeader.headerHeight;
    return CupertinoPageScaffold(
      backgroundColor: AppColors.background(context),
      child: Stack(
        children: [
          Positioned.fill(
            top: top,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CupertinoActivityIndicator(),
                    const SizedBox(height: 16),
                    CupertinoButton.filled(
                      onPressed: () async {
                        final opened = await launchUrl(
                          initialUrl,
                          mode: LaunchMode.externalApplication,
                        );
                        if (!opened && context.mounted) {
                          showAppErrorToast(context.l10n.baota_siteOpenFailed);
                        }
                      },
                      child: Text(context.l10n.baota_siteOpen),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FrostedHeader(
              title: title,
              onBack: () => Navigator.of(context).maybePop(),
              isOverlapping: true,
            ),
          ),
        ],
      ),
    );
  }
}
