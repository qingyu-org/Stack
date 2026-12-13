import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:photo_view/photo_view.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/localization/l10n_x.dart';
import '../components/frosted_scaffold.dart';

/// 图片在线预览（先下载到临时目录再展示）。
class FileImagePreviewPage extends StatefulWidget {
  const FileImagePreviewPage({
    super.key,
    required this.title,
    required this.localPath,
  });

  final String title;
  final String localPath;

  @override
  State<FileImagePreviewPage> createState() => _FileImagePreviewPageState();
}

class _FileImagePreviewPageState extends State<FileImagePreviewPage> {
  @override
  void dispose() {
    // 临时文件只用于本次预览。
    File(widget.localPath).delete().catchError((_) {});
    super.dispose();
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(
        title: widget.title,
        subject: widget.title,
        files: [XFile(widget.localPath)],
        fileNameOverrides: [widget.title],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: widget.title,
      useMiddleTruncate: true,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: _share,
        child: const Icon(TablerIcons.share, size: 19),
      ),
      body: ColoredBox(
        color: const Color(0xFF000000),
        child: PhotoView(
          imageProvider: FileImage(File(widget.localPath)),
          backgroundDecoration: const BoxDecoration(color: Color(0xFF000000)),
          minScale: PhotoViewComputedScale.contained,
          maxScale: PhotoViewComputedScale.covered * 3,
          initialScale: PhotoViewComputedScale.contained,
          loadingBuilder: (context, event) => const Center(
            child: CupertinoActivityIndicator(
              color: CupertinoColors.systemGrey,
            ),
          ),
          errorBuilder: (context, error, stackTrace) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    TablerIcons.photo_off,
                    size: 38,
                    color: Color(0xFF8E8E93),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.baota_filePreviewUnsupported,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF8E8E93),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
