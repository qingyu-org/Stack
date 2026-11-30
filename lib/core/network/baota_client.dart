import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../utils/app_logger.dart';
import 'baota_auth.dart';
import 'network_exceptions.dart';

/// 宝塔面板 HTTP 客户端。
///
/// 与 [DioClient]（1Panel）完全独立：
/// - 统一 `POST`，表单编码；
/// - 每个请求携带 `request_time` / `request_token`；
/// - 不发送 1Panel 的鉴权头与 `CurrentNode` 等节点头；
/// - 把宝塔的 `{"status": false, "msg": "..."}` 业务失败转成统一异常。
class BaotaClient {
  BaotaClient({
    required String baseUrl,
    required String apiKey,
    Duration requestTimeout = _defaultRequestTimeout,
    Map<String, String> customHeaders = const {},
    required String userAgent,
    bool allowInsecureConnections = false,
  }) : _dio = Dio(
         BaseOptions(
           baseUrl: _normalizeBaseUrl(baseUrl),
           connectTimeout: requestTimeout,
           sendTimeout: requestTimeout,
           receiveTimeout: requestTimeout,
           responseType: ResponseType.json,
           validateStatus: (status) =>
               status != null && status >= 200 && status < 300,
           headers: _headers(customHeaders, userAgent),
         ),
       ),
       _apiKey = apiKey {
    _dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.badCertificateCallback = (_, _, _) => allowInsecureConnections;
        return client;
      },
    );
  }

  static const _tag = 'network.baota';
  static const _defaultRequestTimeout = Duration(seconds: 60);

  final Dio _dio;
  String _apiKey;

  Dio get raw => _dio;

  void updateApiKey(String apiKey) => _apiKey = apiKey;

  void dispose() => _dio.close(force: true);

  /// 调用一个宝塔接口。`endpoint` 形如 `/system`、`/site`。
  ///
  /// [failOnStatusFalse] 用于写操作：宝塔写接口用 `{"status": false}` 表示
  /// 失败。读接口（如 `GetSSL`）把 `status` 当作数据字段，因此默认不抛。
  Future<dynamic> post(
    String endpoint, [
    Map<String, Object?> params = const {},
    bool failOnStatusFalse = false,
  ]) async {
    final fields = <String, String>{
      ...BaotaAuth.parameters(_apiKey),
      for (final entry in params.entries)
        if (entry.value != null) entry.key: entry.value.toString(),
    };
    final body = fields.entries
        .map(
          (entry) =>
              '${Uri.encodeQueryComponent(entry.key)}='
              '${Uri.encodeQueryComponent(entry.value)}',
        )
        .join('&');

    try {
      final response = await _dio.post<dynamic>(
        endpoint,
        data: body,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.json,
        ),
      );
      return _unwrap(endpoint, response.data, failOnStatusFalse);
    } on DioException catch (e) {
      throw _toAppException(endpoint, e);
    }
  }

  dynamic _unwrap(String endpoint, dynamic data, bool failOnStatusFalse) {
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.startsWith('<')) {
        throw ApiFormatException(
          '宝塔接口 $endpoint 返回了 HTML 页面。'
          '请确认面板设置中已开启 API 接口，并把当前 IP 加入白名单。',
        );
      }
      if (trimmed.isEmpty) {
        throw ApiFormatException('宝塔接口 $endpoint 返回空响应');
      }
      return trimmed;
    }
    if (data is Map) {
      final status = data['status'];
      final failed =
          failOnStatusFalse &&
          (status == false || status == 'false' || status == 0);
      if (failed) {
        final message = data['msg']?.toString().trim();
        throw ApiBusinessException(
          400,
          message == null || message.isEmpty ? '宝塔接口返回失败' : message,
        );
      }
    }
    if (data == null) {
      throw ApiFormatException('宝塔接口 $endpoint 返回空数据');
    }
    return data;
  }

  AppNetworkException _toAppException(String endpoint, DioException e) {
    final inner = e.error;
    if (inner is AppNetworkException) return inner;

    final status = e.response?.statusCode;
    final msg = e.message ?? e.toString();
    AppLogger.w(
      _tag,
      'Dio 错误 endpoint=$endpoint type=${e.type} status=$status',
    );

    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return NetworkConnectionException('无法连接宝塔面板: $msg');
      case DioExceptionType.badCertificate:
        return const NetworkConnectionException(
          '宝塔面板证书不受信任，连接已阻止。'
          '如果这是你信任的自签名证书，可在设置中启用“允许不安全连接”。',
        );
      case DioExceptionType.cancel:
        return const NetworkConnectionException('请求已取消');
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
        break;
    }

    if (status == 401 || status == 403) {
      return AuthException('宝塔 API 鉴权失败或 IP 未加入白名单', statusCode: status);
    }
    if (status != null && status >= 500) {
      return ServerException('宝塔面板错误: $msg', statusCode: status);
    }
    if (status != null && status >= 400) {
      return HttpException('宝塔接口 HTTP $status', statusCode: status);
    }
    return HttpException('宝塔请求失败: $msg', statusCode: status);
  }

  static String _normalizeBaseUrl(String baseUrl) {
    var value = baseUrl.trim();
    if (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  static Map<String, String> _headers(
    Map<String, String> customHeaders,
    String userAgent,
  ) {
    final headers = <String, String>{
      HttpHeaders.acceptHeader: 'application/json',
      'Accept-Language': 'zh',
    };
    for (final entry in customHeaders.entries) {
      if (entry.key.toLowerCase() == HttpHeaders.userAgentHeader) continue;
      headers[entry.key] = entry.value;
    }
    headers[HttpHeaders.userAgentHeader] = userAgent;
    return headers;
  }
}
