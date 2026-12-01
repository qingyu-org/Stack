import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 宝塔面板 API 鉴权。
///
/// 规则（官方文档）：`request_token = md5(request_time + md5(api_sk))`。
/// 与 1Panel 的 `md5("1panel" + apiKey + timestamp)` 头鉴权完全独立，
/// 因此宝塔请求走自己的客户端，不复用 1Panel 拦截器。
class BaotaAuth {
  const BaotaAuth._();

  /// 对外的两层 MD5 签名。
  static String sign(String apiKey, String requestTime) {
    final keyHash = md5.convert(utf8.encode(apiKey)).toString();
    return md5.convert(utf8.encode('$requestTime$keyHash')).toString();
  }

  /// 秒级时间戳字符串，允许注入固定时钟以便测试。
  static String timestamp([DateTime? now]) {
    final value = now ?? DateTime.now();
    return (value.millisecondsSinceEpoch ~/ 1000).toString();
  }

  /// 生成每次请求附带的鉴权字段。
  static Map<String, String> signedFields(String apiKey, {DateTime? now}) {
    final time = timestamp(now);
    return {'request_time': time, 'request_token': sign(apiKey, time)};
  }

  /// 生成每次请求都要携带的公共表单参数。
  ///
  /// 与 [signedFields] 等价，保留该方法以兼容现有宝塔仓库调用。
  static Map<String, String> parameters(String apiKey, {DateTime? now}) {
    return signedFields(apiKey, now: now);
  }
}
