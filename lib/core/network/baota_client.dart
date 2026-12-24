import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../utils/app_logger.dart';
import 'app_user_agent.dart';
import 'baota_auth.dart';
import 'network_exceptions.dart';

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

/// 宝塔面板 HTTP 客户端。
///
/// 与 [DioClient]（1Panel）完全独立：
/// - 统一 `POST`，表单编码；
/// - 每个请求携带 `request_time` / `request_token`；
/// - 不发送 1Panel 的鉴权头与 `CurrentNode` 等节点头；
/// - 同时提供新的统一异常接口和旧版 [BaotaException] 接口，供两套
///   宝塔仓库共用。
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

  /// 兼容旧版仓库对公开 `apiKey` 字段的读取。
  String get apiKey => _apiKey;

  /// 注入固定时间（仅测试使用）。
  DateTime Function() clock = DateTime.now;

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
    Map<String, Object?> query = const {},
    bool tolerateEmpty = false,
  ]) async =>
      _post(endpoint, params, failOnStatusFalse, query, null, tolerateEmpty);

  /// 与 [post] 相同，但允许单个请求覆盖超时时间（例如需要拉取镜像的容器创建）。
  Future<dynamic> postWithTimeout(
    String endpoint,
    Map<String, Object?> params, {
    bool failOnStatusFalse = false,
    Duration? timeout,
  }) {
    return _post(endpoint, params, failOnStatusFalse, const {}, timeout);
  }

  Future<dynamic> _post(
    String endpoint,
    Map<String, Object?> params,
    bool failOnStatusFalse,
    Map<String, Object?> query, [
    Duration? timeout,
    bool tolerateEmpty = false,
  ]) async {
    // 宝塔用 query 里的 `action` 分发接口；放进表单体时部分版本会直接
    // 返回「指定参数无效」。因此这里统一把 action 提到 query。
    // 插件分发（`action=a&name=&s=`）的 name/s 也必须走 query。
    final action = params['action']?.toString();
    final fields = <String, String>{
      ...BaotaAuth.parameters(_apiKey),
      for (final entry in params.entries)
        if (entry.key != 'action' && entry.value != null)
          entry.key: entry.value.toString(),
    };
    final body = fields.entries
        .map(
          (entry) =>
              '${Uri.encodeQueryComponent(entry.key)}='
              '${Uri.encodeQueryComponent(entry.value)}',
        )
        .join('&');
    final queryParameters = <String, Object?>{
      if (action != null && action.isNotEmpty) 'action': action,
      for (final entry in query.entries)
        if (entry.value != null) entry.key: entry.value.toString(),
    };

    try {
      final response = await _dio.post<dynamic>(
        endpoint,
        queryParameters: queryParameters.isEmpty ? null : queryParameters,
        data: body,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.json,
          sendTimeout: timeout,
          receiveTimeout: timeout,
        ),
      );
      return _unwrap(endpoint, response.data, failOnStatusFalse, tolerateEmpty);
    } on DioException catch (e) {
      throw _toAppException(endpoint, e);
    }
  }

  /// 旧版仓库使用的签名表单 POST。
  Future<Object?> postForm(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? fields,
  }) {
    final body = <String, dynamic>{
      ...BaotaAuth.signedFields(_apiKey, now: clock()),
      ...?fields,
    };
    return _run(
      () => _dio.post<Object?>(
        path,
        queryParameters: query,
        data: body,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.plain,
        ),
      ),
    );
  }

  /// 旧版仓库使用的签名 GET（宝塔 Docker 插件部分接口使用 GET）。
  Future<Object?> getSigned(String path, {Map<String, dynamic>? query}) {
    final params = <String, dynamic>{
      ...?query,
      ...BaotaAuth.signedFields(_apiKey, now: clock()),
    };
    return _run(
      () => _dio.get<Object?>(
        path,
        queryParameters: params,
        options: Options(responseType: ResponseType.plain),
      ),
    );
  }

  /// 上传文件到面板目录。
  ///
  /// 宝塔上传接口使用分片协议；[bytes] 一次性上传整个文件（`f_start=0`，
  /// `f_size` 为总大小），面板写入临时文件后自动重命名。
  Future<void> uploadSigned(
    String path, {
    required String dirPath,
    required String fileName,
    required List<int> bytes,
  }) async {
    final form = FormData.fromMap({
      ...BaotaAuth.signedFields(_apiKey, now: clock()),
      'f_name': fileName,
      'f_path': dirPath,
      'f_size': bytes.length,
      'f_start': 0,
      'blob': MultipartFile.fromBytes(bytes, filename: fileName),
    });
    try {
      final response = await _dio.post<dynamic>(
        path,
        queryParameters: {'action': 'upload'},
        data: form,
        options: Options(
          contentType: 'multipart/form-data',
          responseType: ResponseType.json,
          sendTimeout: const Duration(minutes: 5),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      _unwrap(path, response.data, true);
    } on DioException catch (error) {
      throw _toAppException(path, error);
    }
  }

  /// 下载文件到本地路径。
  ///
  /// 宝塔的 `/download` 路由是普通 GET 文件流，但同样要求签名参数。这里不复用
  /// [getSigned]，因为它会把响应当 JSON/文本解析；二进制文件必须按流写入。
  Future<void> downloadSigned(
    String path,
    String savePath, {
    Map<String, dynamic>? query,
    void Function(int received, int total)? onReceiveProgress,
  }) async {
    final params = <String, dynamic>{
      ...?query,
      ...BaotaAuth.signedFields(_apiKey, now: clock()),
    };
    try {
      final response = await _dio.download(
        path,
        savePath,
        queryParameters: params,
        onReceiveProgress: onReceiveProgress,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      final contentType =
          response.headers.value(Headers.contentTypeHeader)?.toLowerCase() ??
          '';
      final file = File(savePath);
      if (await file.exists()) {
        final length = await file.length();
        if (length == 0) {
          throw BaotaException(
            BaotaFailureKind.response,
            '面板返回了空文件',
            statusCode: response.statusCode,
          );
        }
        List<int> head;
        final raf = await file.open();
        try {
          head = await raf.read(64);
        } finally {
          await raf.close();
        }
        final prefix = String.fromCharCodes(head).trimLeft();
        final looksLikeTextError =
            prefix.startsWith('{') ||
            prefix.startsWith('[') ||
            prefix.startsWith('<!DOCTYPE') ||
            prefix.startsWith('<!doctype') ||
            prefix.startsWith('<html') ||
            prefix.startsWith('<HTML');
        if (looksLikeTextError ||
            contentType.contains('application/json') ||
            contentType.contains('text/html')) {
          if (length <= 1024 * 1024) {
            try {
              final text = await file.readAsString();
              final trimmed = text.trim();
              if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
                final decoded = jsonDecode(trimmed);
                if (decoded is Map) {
                  final map = Map<String, dynamic>.from(decoded);
                  final status = map['status'];
                  if (status == false ||
                      status == 0 ||
                      status == '0' ||
                      status == -1 ||
                      status == '-1') {
                    final message = _messageOf(map);
                    throw BaotaException(
                      BaotaFailureKind.business,
                      message.isEmpty ? '面板拒绝了下载请求' : message,
                      statusCode: response.statusCode,
                    );
                  }
                }
              } else if (trimmed.toLowerCase().startsWith('<!doctype') ||
                  trimmed.toLowerCase().startsWith('<html')) {
                throw BaotaException(
                  BaotaFailureKind.response,
                  '面板返回了 HTML 页面而非文件',
                  statusCode: response.statusCode,
                );
              }
            } on FormatException {
              // 不是 JSON 错误响应，保留下载结果。
            } on FileSystemException {
              // 二进制文件无法按 UTF-8 读取，保留下载结果。
            }
          }
        }
      }
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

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

  dynamic _unwrap(
    String endpoint,
    dynamic data,
    bool failOnStatusFalse, [
    bool tolerateEmpty = false,
  ]) {
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.startsWith('<')) {
        throw ApiFormatException(
          '宝塔接口 $endpoint 返回了 HTML 页面。'
          '请确认面板设置中已开启 API 接口，并把当前 IP 加入白名单。',
        );
      }
      if (trimmed.isEmpty) {
        // 插件分发的“没配置 = 空 body”由调用方决定怎么兜底。
        if (tolerateEmpty) return null;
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
      if (tolerateEmpty) return null;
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
      default:
        // Newer Dio releases may add enum values; map them like unknown.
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
      default:
        // Newer Dio releases may add enum values; map them like unknown.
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
