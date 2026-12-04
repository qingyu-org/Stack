import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/presentation/common/file/panel_file_source.dart';
import 'package:featherstack/presentation/common/file/panel_files_view.dart';

class _FakeFileSource implements PanelFileSource {
  @override
  String get initialPath => '/www/wwwroot';

  @override
  int get maxEditBytes => 3 * 1024 * 1024;

  @override
  String get rootLabel => '/';

  @override
  String get rootPath => '/';

  @override
  String parentPath(String path) {
    if (path.isEmpty || path == '/') return '/';
    final index = path.replaceAll(RegExp(r'/+$'), '').lastIndexOf('/');
    return index <= 0 ? '/' : path.substring(0, index);
  }

  @override
  String joinPath(String parent, String name) {
    if (parent.isEmpty || parent == '/') return '/$name';
    return '${parent.replaceAll(RegExp(r'/+$'), '')}/$name';
  }

  @override
  List<String> segments(String path) => path
      .split('/')
      .where((segment) => segment.isNotEmpty)
      .toList(growable: false);

  @override
  String absolutePath(List<String> segments) =>
      segments.isEmpty ? '/' : '/${segments.join('/')}';

  @override
  Future<PanelFileListing> list(String path) async => const PanelFileListing(
    path: '/www/wwwroot',
    entries: [
      PanelFileEntry(
        name: 'site-a',
        path: '/www/wwwroot/site-a',
        isDirectory: true,
      ),
      PanelFileEntry(
        name: 'index.html',
        path: '/www/wwwroot/index.html',
        isDirectory: false,
        size: 128,
      ),
    ],
  );

  @override
  Future<PanelFileContent> read(String path) async =>
      const PanelFileContent(text: '');

  @override
  Future<void> save(String path, String content, {int? stMtime}) async {}

  @override
  Future<void> createDirectory(String path) async {}

  @override
  Future<void> createFile(String path) async {}

  @override
  Future<void> delete(String path, {required bool isDirectory}) async {}

  @override
  Future<void> rename(String source, String target) async {}

  @override
  bool get supportsFileCopy => false;

  @override
  bool get supportsArchive => false;

  @override
  bool get supportsPermissions => false;

  @override
  bool get requiresAbsolutePaths => false;

  @override
  Future<void> copy(String source, String target) async {
    throw UnsupportedError('copy');
  }

  @override
  Future<void> compress({
    required String dirPath,
    required List<String> names,
    required String archivePath,
  }) async {
    throw UnsupportedError('compress');
  }

  @override
  Future<void> extract({
    required String archivePath,
    required String targetDir,
  }) async {
    throw UnsupportedError('extract');
  }

  @override
  Future<void> setPermissions({
    required String path,
    required String mode,
    required String owner,
  }) async {
    throw UnsupportedError('permissions');
  }

  @override
  Future<void> upload({
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  }) async {}

  @override
  Future<void> download(String remotePath, String savePath) async {}
}

void main() {
  testWidgets('shared file browser renders directories and files', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CupertinoPageScaffold(
            child: PanelFilesView(source: _FakeFileSource()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('site-a'), findsOneWidget);
    expect(find.text('index.html'), findsOneWidget);
    expect(find.text('www'), findsOneWidget);
  });
}
