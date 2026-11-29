import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'app_user_agent.dart';
import 'baota_auth.dart';

/// 宝塔 API 失败类别，用于界面区分网络、证书、鉴权、能力缺失等状态。
enum BaotaFailureKind {
  network,
  tls,
  auth,
  unsupported,
  server,
  business,
  response,
}

class BaotaException implements Exception {
  const BaotaException(
    this.kind,
    this.message, {
    this.statusCode,
    this.rawMessage,
  });

  final BaotaFailureKind kind;
  final String message;
  final int? statusCode;

  /// 面板返回的原始消息，已去掉密钥等敏感内容，便于诊断。
  final String? rawMessage;

  @override
  String toString() => 'BaotaException($kind): $message';
}

/// 宝塔 Panel API 客户端。
///
/// 与 [DioClient] 分开实现：宝塔使用表单 POST + `request_time` /
/// `request_token`，不能复用 1Panel 的 Header 鉴权和 `/api/v2` 路由。
class BaotaClient {
  BaotaClient({
    required String baseUrl,
    required this.apiKey,
    required String userAgent,
    Duration requestTimeout = const Duration(seconds: 30),
    bool allowInsecureConnections = false,
  }) : _dio = Dio(
         BaseOptions(
           baseUrl: _normalizeBaseUrl(baseUrl),
           connectTimeout: requestTimeout,
           sendTimeout: requestTimeout,
           receiveTimeout: requestTimeout,
           headers: {
             'Accept': 'application/json',
             HttpHeaders.userAgentHeader: userAgent,
           },
           responseType: ResponseType.plain,
           validateStatus: (status) =>
               status != null && status >= 200 && status < 300,
         ),
       ) {
    _dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.badCertificateCallback = (_, _, _) => allowInsecureConnections;
        return client;
      },
    );
  }

  final Dio _dio;
  final String apiKey;

  Dio get raw => _dio;

  /// 注入固定时间（仅测试使用）。
  DateTime Function() clock = DateTime.now;

  static String _normalizeBaseUrl(String value) {
    var url = value.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// 发送带签名的表单 POST 请求。
  Future<Object?> postForm(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? fields,
  }) {
    final body = <String, dynamic>{
      ...BaotaAuth.signedFields(apiKey, now: clock()),
      ...?fields,
    };
    return _run(
      () => _dio.post<Object?>(
        path,
        queryParameters: query,
        data: body,
        options: Options(contentType: Headers.formUrlEncodedContentType),
      ),
    );
  }

  /// 发送带签名的 GET 请求（宝塔 Docker 插件部分接口使用 GET）。
  Future<Object?> getSigned(String path, {Map<String, dynamic>? query}) {
    final params = <String, dynamic>{
      ...?query,
      ...BaotaAuth.signedFields(apiKey, now: clock()),
    };
    return _run(() => _dio.get<Object?>(path, queryParameters: params));
  }

  void dispose() => _dio.close(force: true);

  Future<Object?> _run(Future<Response<Object?>> Function() action) async {
    try {
      final response = await action();
      return _decodeResponse(response);
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  Object? _decodeResponse(Response<Object?> response) {
    final data = response.data;
    Object? decoded = data;
    if (data is String) {
      final text = data.trim();
      if (text.isEmpty) return null;
      try {
        decoded = jsonDecode(text);
      } catch (_) {
        throw BaotaException(
          BaotaFailureKind.response,
          '面板返回了无法解析的响应',
          statusCode: response.statusCode,
        );
      }
    }

    if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      final status = map['status'];
      final isFalse = status == false || status == 0 || status == '0';
      if (isFalse) {
        final message = _messageOf(map);
        throw BaotaException(
          _classifyMessage(message),
          message.isEmpty ? '面板拒绝了该请求' : message,
          statusCode: response.statusCode,
          rawMessage: message,
        );
      }
      return map;
    }
    if (decoded is List) return decoded;
    return decoded;
  }

  static String _messageOf(Map<String, dynamic> map) {
    for (final key in ['msg', 'message', 'error']) {
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }

  static BaotaFailureKind _classifyMessage(String message) {
    final text = message.toLowerCase();
    if (text.contains('白名单') ||
        text.contains('whitelist') ||
        (text.contains('ip') && text.contains('allow')) ||
        text.contains('密钥') ||
        text.contains('token') ||
        text.contains('unauthorized') ||
        text.contains('authorization') ||
        text.contains('登录')) {
      return BaotaFailureKind.auth;
    }
    if (text.contains('不支持') ||
        text.contains('not support') ||
        text.contains('not found') ||
        text.contains('不存在')) {
      return BaotaFailureKind.unsupported;
    }
    return BaotaFailureKind.business;
  }

  BaotaException _mapDioException(DioException error) {
    final status = error.response?.statusCode;
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const BaotaException(
          BaotaFailureKind.network,
          '连接宝塔面板超时，请检查地址、端口和网络',
        );
      case DioExceptionType.connectionError:
        return BaotaException(
          BaotaFailureKind.network,
          '无法连接宝塔面板：${error.message ?? error}',
        );
      case DioExceptionType.badCertificate:
        return const BaotaException(
          BaotaFailureKind.tls,
          '宝塔面板证书不受信任。请使用受信任的 HTTPS 证书，或在设置中显式允许不安全连接',
        );
      case DioExceptionType.cancel:
        return const BaotaException(BaotaFailureKind.network, '请求已取消');
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
        break;
    }

    if (status == 401 || status == 403) {
      return BaotaException(
        BaotaFailureKind.auth,
        '宝塔面板鉴权失败，请检查 API 接口密钥和 IP 白名单',
        statusCode: status,
      );
    }
    if (status == 404) {
      return BaotaException(
        BaotaFailureKind.unsupported,
        '当前宝塔面板版本不支持该接口',
        statusCode: status,
      );
    }
    if (status != null && status >= 500) {
      return BaotaException(
        BaotaFailureKind.server,
        '宝塔面板返回服务器错误（HTTP $status）',
        statusCode: status,
      );
    }
    return BaotaException(
      BaotaFailureKind.response,
      '宝塔面板请求失败：${error.message ?? error}',
      statusCode: status,
    );
  }
}

/// 宝塔客户端构建辅助；便于连接测试与仓库注入固定 User-Agent。
Future<BaotaClient> createBaotaClient({
  required String host,
  required int port,
  required String apiKey,
  required bool isHttps,
  Duration requestTimeout = const Duration(seconds: 30),
  bool allowInsecureConnections = false,
}) async {
  final scheme = isHttps ? 'https' : 'http';
  final hostPart = host.contains(':') && !host.startsWith('[')
      ? '[$host]'
      : host;
  return BaotaClient(
    baseUrl: '$scheme://$hostPart:$port',
    apiKey: apiKey,
    userAgent: await AppUserAgent.value,
    requestTimeout: requestTimeout,
    allowInsecureConnections: allowInsecureConnections,
  );
}
