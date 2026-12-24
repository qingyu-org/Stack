import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/data/services/app_update_downloader.dart';
import 'package:featherstack/data/services/app_update_service.dart';

void main() {
  late HttpServer server;
  late DioAppUpdateDownloader downloader;
  late Directory tempDir;
  late List<int> apkBytes;

  setUp(() async {
    apkBytes = [0x50, 0x4B, 0x03, 0x04, ...List<int>.filled(2044, 7)];
    tempDir = await Directory.systemTemp.createTemp('featherstack_update_');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path == '/valid.apk') {
        request.response.contentLength = apkBytes.length;
        request.response.add(apkBytes);
      } else if (request.uri.path == '/html.apk') {
        final bytes = '<html>error</html>'.codeUnits;
        request.response.contentLength = bytes.length;
        request.response.add(bytes);
      } else if (request.uri.path == '/short.apk') {
        request.response.contentLength = apkBytes.length;
        request.response.add(apkBytes);
      } else {
        request.response.statusCode = 404;
        request.response.write('missing');
      }
      await request.response.close();
    });
    downloader = DioAppUpdateDownloader();
  });

  tearDown(() async {
    downloader.dispose();
    await server.close(force: true);
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  AppUpdateAsset asset(String name, String path, {int? size}) => AppUpdateAsset(
    name: name,
    downloadUrl: 'http://127.0.0.1:${server.port}$path',
    size: size ?? 0,
  );

  test('downloads a valid APK and reports progress', () async {
    final savePath = '${tempDir.path}/valid.apk';
    final progress = <int>[];
    final result = await downloader.download(
      asset: asset(
        'FeatherStack-test.apk',
        '/valid.apk',
        size: apkBytes.length,
      ),
      savePath: savePath,
      onProgress: (received, total) {
        expect(total, apkBytes.length);
        progress.add(received);
      },
    );

    expect(result.path, savePath);
    expect(result.bytes, apkBytes.length);
    expect(await File(savePath).readAsBytes(), apkBytes);
    expect(progress, isNotEmpty);
    expect(progress.last, apkBytes.length);
    expect(await File('$savePath.part').exists(), isFalse);
  });

  test('rejects responses that are not a ZIP/APK package', () async {
    final savePath = '${tempDir.path}/html.apk';
    final size = '<html>error</html>'.length;
    await expectLater(
      downloader.download(
        asset: asset('bad.apk', '/html.apk', size: size),
        savePath: savePath,
      ),
      throwsA(isA<AppUpdateInvalidPackageException>()),
    );
    expect(await File(savePath).exists(), isFalse);
    expect(await File('$savePath.part').exists(), isFalse);
  });

  test(
    'rejects a truncated download whose length differs from the asset',
    () async {
      final savePath = '${tempDir.path}/short.apk';
      await expectLater(
        downloader.download(
          asset: asset('short.apk', '/short.apk', size: apkBytes.length + 10),
          savePath: savePath,
        ),
        throwsA(isA<AppUpdateInvalidPackageException>()),
      );
      expect(await File(savePath).exists(), isFalse);
      expect(await File('$savePath.part').exists(), isFalse);
    },
  );

  test('maps HTTP errors to a readable download failure', () async {
    final savePath = '${tempDir.path}/missing.apk';
    await expectLater(
      downloader.download(
        asset: asset('missing.apk', '/missing.apk', size: 10),
        savePath: savePath,
      ),
      throwsA(
        isA<AppUpdateDownloadException>().having(
          (error) => error.message,
          'message',
          contains('404'),
        ),
      ),
    );
    expect(await File(savePath).exists(), isFalse);
    expect(await File('$savePath.part').exists(), isFalse);
  });
}
