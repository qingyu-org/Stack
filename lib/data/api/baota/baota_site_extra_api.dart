import 'dart:convert';

import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_extra_dtos.dart';
import 'baota_file_api.dart';

/// 宝塔站点扩展能力：伪静态、TLS 版本、站点级 301 与站点备份。
///
/// 这些接口在 v11/v13 之间的参数名有差异，调用时优先使用官方文档中的
/// 形式；只有在明确失败后才尝试兼容写法，避免把网络错误误判为版本差异。
class BaotaSiteExtraApi {
  const BaotaSiteExtraApi(this._client);

  final BaotaClient _client;

  static const _site = '/site';

  /// 可用伪静态模板名；`0.当前` 是面板的占位项，不是模板。
  Future<List<String>> getRewriteTemplates(String siteName) async {
    final data = await _client.post(_site, {
      'action': 'GetRewriteList',
      'siteName': siteName,
    });
    final list = data is Map ? data['rewrite'] : data;
    if (list is! List) return const [];
    return [
      for (final item in list)
        if ('$item'.trim().isNotEmpty && '$item'.trim() != '0.当前')
          '$item'.trim(),
    ];
  }

  /// 读取站点当前的伪静态规则内容。
  ///
  /// 面板没有“读取当前规则内容”的独立 action，实际规则保存在
  /// `vhost/rewrite/<域名>.conf`；这里按 Nginx、Apache 两种路径依次尝试。
  Future<String> getRewriteContent(String siteName) async {
    final fileApi = BaotaFileApi(_client);
    final candidates = [
      '/www/server/panel/vhost/rewrite/$siteName.conf',
      '/www/server/panel/vhost/apache/rewrite/$siteName.conf',
    ];
    Object? lastError;
    for (final path in candidates) {
      try {
        final body = await fileApi.getFileBody(path);
        return body.data;
      } catch (error) {
        lastError = error;
      }
    }
    if (lastError != null) throw lastError;
    return '';
  }

  /// 套用模板。`SetRewriteLists` 是批量接口，这里只传当前站点。
  Future<void> applyRewriteTemplate({
    required String siteName,
    required String template,
  }) async {
    await _client.post(_site, {
      'action': 'SetRewriteLists',
      'sites': jsonEncode([
        {'name': siteName},
      ]),
      'rewrite_data': template,
    }, true);
  }

  /// 保存自定义规则并立即套用。
  ///
  /// `SetRewriteTel` 把内容写成以站点名命名的模板，再用 `SetRewriteLists`
  /// 套用，和面板前端“保存当前规则”的行为一致。
  Future<void> saveRewriteContent({
    required String siteName,
    required String content,
  }) async {
    await _client.post(_site, {
      'action': 'SetRewriteTel',
      'name': siteName,
      'data': content,
    }, true);
    await applyRewriteTemplate(siteName: siteName, template: siteName);
  }

  Future<BaotaTlsProtocols> getTlsProtocols({String siteName = ''}) async {
    final data = await _client.post(_site, {
      'action': 'get_ssl_protocol',
      if (siteName.isNotEmpty) 'siteName': siteName,
    });
    if (data is Map) {
      final parsed = BaotaTlsProtocols.fromJson(
        Map<String, dynamic>.from(data),
      );
      if (!parsed.isEmpty) return parsed;
    }
    return const BaotaTlsProtocols({});
  }

  /// 设置 TLS 版本开关。
  ///
  /// 文档同时存在“布尔字段”和“单协议”两种写法：先按布尔字段一次提交，
  /// 失败后再逐个协议尝试，兼容不同面板版本。
  Future<void> setTlsProtocols({
    required String siteName,
    required Map<String, bool> protocols,
  }) async {
    if (protocols.isEmpty) return;
    Object? lastError;
    try {
      await _client.post(_site, {
        'action': 'set_ssl_protocol',
        'siteName': siteName,
        for (final entry in protocols.entries)
          entry.key: entry.value ? 'true' : 'false',
      }, true);
      return;
    } catch (error) {
      lastError = error;
    }

    for (final entry in protocols.entries) {
      try {
        await _client.post(_site, {
          'action': 'set_ssl_protocol',
          'siteName': siteName,
          'protocol': entry.key,
          'status': entry.value ? '1' : '0',
        }, true);
      } catch (error) {
        lastError = error;
        if (entry.value) {
          try {
            await _client.post(_site, {
              'action': 'set_ssl_protocol',
              'siteName': siteName,
              'protocol': entry.key,
            }, true);
          } catch (error) {
            lastError = error;
          }
        }
      }
    }
    if (lastError != null) throw lastError;
  }

  Future<Baota301Status> get301Status(String siteName) async {
    final data = await _client.post(_site, {
      'action': 'Get301Status',
      'siteName': siteName,
    });
    if (data is! Map) return const Baota301Status();
    return Baota301Status.fromJson(Map<String, dynamic>.from(data));
  }

  Future<void> set301Status({
    required String siteName,
    required String source,
    required String target,
  }) async {
    await _client.post(_site, {
      'action': 'Set301Status',
      'siteName': siteName,
      'srcDomain': _withScheme(source),
      'toDomain': _withScheme(target),
      'type': '1',
    }, true);
  }

  /// 关闭 301：面板没有独立的关闭 action，传空来源/目标让面板移除规则。
  Future<void> clear301Status(String siteName) async {
    await _client.post(_site, {
      'action': 'Set301Status',
      'siteName': siteName,
      'srcDomain': '',
      'toDomain': '',
      'type': '1',
    }, true);
  }

  Future<void> backupSite(int siteId) async {
    await _client.post(_site, {'action': 'ToBackup', 'id': siteId}, true);
  }

  /// 设置站点到期时间；`0000-00-00` 表示永久有效。
  Future<void> setSiteEdate({
    required String siteId,
    required String edate,
  }) async {
    await _client.post(_site, {
      'action': 'SetEdate',
      'id': siteId,
      'edate': edate,
    }, true);
  }

  static String _withScheme(String value) {
    final text = value.trim();
    if (text.isEmpty) return text;
    if (text.startsWith('http://') || text.startsWith('https://')) return text;
    return 'http://$text';
  }
}
