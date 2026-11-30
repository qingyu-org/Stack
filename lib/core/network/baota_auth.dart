import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 宝塔面板 API 鉴权。
///
/// 规则（官方文档）：`request_token = md5(request_time + md5(api_sk))`。
/// 与 1Panel 的 `md5("1panel" + apiKey + timestamp)` 头鉴权完全独立，
/// 因此宝塔请求走自己的客户端，不复用 1Panel 拦截器。
class BaotaAuth {
  const BaotaAuth._();

  static String sign(String apiKey, String requestTime) {
    final keyHash = md5.convert(utf8.encode(apiKey)).toString();
    return md5.convert(utf8.encode('$requestTime$keyHash')).toString();
  }

  /// 生成每次请求都要携带的公共表单参数。
  static Map<String, String> parameters(
    String apiKey, {
    DateTime? now,
  }) {
    final requestTime = (now ?? DateTime.now())
        .millisecondsSinceEpoch
        .toString()
        .substring(0, 10);
    return {
      'request_time': requestTime,
      'request_token': sign(apiKey, requestTime),
    };
  }
}
