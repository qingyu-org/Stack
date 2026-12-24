import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'app_update_service.dart';

class AppUpdateDownloadResult {
  const AppUpdateDownloadResult({required this.path, required this.bytes});

  final String path;
  final int bytes;
}

class AppUpdateCancelled implements Exception {
  const AppUpdateCancelled();
}

class AppUpdateDownloadException implements Exception {
  const AppUpdateDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 下载的 APK 为空、被截断或不是合法的 ZIP/APK 文件。
class AppUpdateInvalidPackageException implements Exception {
  const AppUpdateInvalidPackageException();

  @override
  String toString() => '下载的文件不是有效的安装包';
}

typedef AppUpdateProgressCallback = void Function(int received, int total);

/// 应用更新安装包下载器。
///
/// 先写入同目录的 `.part` 临时文件，长度与文件头校验通过后再改名为正式
/// 文件；取消或失败时不会留下半截文件。
abstract class AppUpdateDownloader {
  Future<String> prepareDownloadPath(AppUpdateAsset asset);

  Future<AppUpdateDownloadResult> download({
    required AppUpdateAsset asset,
    required String savePath,
    AppUpdateProgressCallback? onProgress,
    CancelToken? cancelToken,
  });
}

class DioAppUpdateDownloader implements AppUpdateDownloader {
  DioAppUpdateDownloader({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              headers: const {
                'Accept': 'application/octet-stream',
                'User-Agent': 'FeatherStack-Update',
              },
            ),
          );

  final Dio _dio;

  void dispose() => _dio.close(force: true);

  @override
  Future<String> prepareDownloadPath(AppUpdateAsset asset) async {
    final tempDir = await getTemporaryDirectory();
    final updateDir = Directory('${tempDir.path}/updates');
    await updateDir.create(recursive: true);
    // 每次重新下载前清理旧安装包，避免缓存目录无限增长。
    try {
      await for (final entity in updateDir.list()) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // 忽略单个旧文件清理失败。
        }
      }
    } catch (_) {
      // 缓存目录读取失败时继续使用新文件名。
    }
    var safeName = asset.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    safeName = safeName.replaceAll(RegExp(r'^\.+'), '');
    if (safeName.isEmpty) safeName = 'FeatherStack-update.apk';
    if (!safeName.toLowerCase().endsWith('.apk')) safeName = '$safeName.apk';
    return '${updateDir.path}/$safeName';
  }

  @override
  Future<AppUpdateDownloadResult> download({
    required AppUpdateAsset asset,
    required String savePath,
    AppUpdateProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    final uri = Uri.tryParse(asset.downloadUrl);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const AppUpdateDownloadException('安装包下载地址无效');
    }
    final target = File(savePath);
    await target.parent.create(recursive: true);
    final partFile = File('$savePath.part');
    if (await partFile.exists()) await partFile.delete();

    try {
      final response = await _dio.download(
        asset.downloadUrl,
        partFile.path,
        cancelToken: cancelToken,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          final effectiveTotal = total > 0 ? total : asset.size;
          onProgress?.call(received, effectiveTotal);
        },
        options: Options(
          receiveTimeout: const Duration(minutes: 10),
          followRedirects: true,
        ),
      );
      final status = response.statusCode;
      if (status != null && status != 200 && status != 206) {
        throw AppUpdateDownloadException('下载失败（HTTP $status）');
      }
      final length = await partFile.length();
      if (length <= 0) {
        throw const AppUpdateInvalidPackageException();
      }
      if (asset.size > 0 && length != asset.size) {
        throw const AppUpdateInvalidPackageException();
      }
      final raf = await partFile.open();
      try {
        final header = await raf.read(2);
        if (header.length < 2 || header[0] != 0x50 || header[1] != 0x4B) {
          throw const AppUpdateInvalidPackageException();
        }
      } finally {
        await raf.close();
      }
      if (await target.exists()) await target.delete();
      final saved = await partFile.rename(target.path);
      return AppUpdateDownloadResult(path: saved.path, bytes: length);
    } on DioException catch (error) {
      await _deleteIfExists(partFile);
      if (error.type == DioExceptionType.cancel) {
        throw const AppUpdateCancelled();
      }
      throw AppUpdateDownloadException(_describeDioError(error));
    } on AppUpdateDownloadException {
      await _deleteIfExists(partFile);
      rethrow;
    } on AppUpdateInvalidPackageException {
      await _deleteIfExists(partFile);
      rethrow;
    } on FileSystemException catch (error) {
      await _deleteIfExists(partFile);
      throw AppUpdateDownloadException('无法写入更新文件: ${error.message}');
    }
  }

  static String _describeDioError(DioException error) {
    final status = error.response?.statusCode;
    if (status != null) return '下载失败（HTTP $status）';
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => '下载超时，请检查网络后重试',
      DioExceptionType.connectionError => '网络连接失败，请检查网络后重试',
      _ =>
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : '下载更新失败',
    };
  }

  static Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 清理临时文件失败不影响错误反馈。
    }
  }
}
