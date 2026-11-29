import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 宝塔面板 Panel API 的签名逻辑。
///
/// 官方要求：
/// - `request_time` 为秒级 Unix 时间戳；
/// - `request_token = md5(request_time + md5(api_sk))`。
///
/// 签名只在内存中计算，不持久化时间戳或密钥摘要。
class BaotaAuth {
  const BaotaAuth._();

  /// 对外的两层 MD5 签名。
  static String sign(String apiSk, String requestTime) {
    final keyHash = md5.convert(utf8.encode(apiSk)).toString();
    return md5.convert(utf8.encode('$requestTime$keyHash')).toString();
  }

  /// 秒级时间戳字符串，允许注入固定时钟以便测试。
  static String timestamp([DateTime? now]) {
    final value = now ?? DateTime.now();
    return (value.millisecondsSinceEpoch ~/ 1000).toString();
  }

  /// 生成每次请求附带的鉴权字段。
  static Map<String, String> signedFields(String apiSk, {DateTime? now}) {
    final time = timestamp(now);
    return {'request_time': time, 'request_token': sign(apiSk, time)};
  }
}
