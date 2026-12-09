import 'dart:convert';

import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_extra_dtos.dart';

/// 宝塔 Java 项目模块（`/mod/java/project/*`）。
///
/// 面板的 Java 插件全部使用签名 GET；项目以 `project_name` 标识。
/// 未安装 Java 插件时接口返回 404，由界面展示“不支持”状态。
class BaotaJavaApi {
  const BaotaJavaApi(this._client);

  final BaotaClient _client;

  static const basePath = '/mod/java/project';

  Future<List<BaotaJavaProject>> listProjects() async {
    final data = await _client.getSigned('$basePath/project_list/stype');
    return BaotaJavaProject.listFromJson(data);
  }

  Future<void> start(String name) =>
      _operate('start_project', name);

  Future<void> stop(String name) => _operate('stop_project', name);

  Future<void> restart(String name) =>
      _operate('restart_project', name);

  Future<void> forceStop(String name) =>
      _operate('force_stop', name);

  /// 从面板移除项目，不删除实际文件。
  Future<void> remove(String name) =>
      _operate('remove_project', name);

  /// 项目详情；只保留可展示的标量字段。
  Future<Map<String, String>> getProjectInfo(String name) async {
    final data = await _client.getSigned(
      '$basePath/get_project_info/stype',
      query: {'project_name': name},
    );
    return _stringMap(_messageMap(data) ?? data);
  }

  /// Spring Boot 日志文件列表。
  Future<List<String>> getLogFiles(String name) async {
    final data = await _client.getSigned(
      '$basePath/get_spring_log_list/stype',
      query: {'project_name': name},
    );
    final raw = _messageValue(data) ?? data;
    final files = <String>[];
    if (raw is List) {
      for (final item in raw) {
        final value = item is Map
            ? '${item['name'] ?? item['file'] ?? item['filename'] ?? ''}'
            : '$item';
        if (value.trim().isNotEmpty) files.add(value.trim());
      }
    }
    return files;
  }

  /// 读取日志文件内容。
  Future<String> getLogData({
    required String name,
    required String file,
  }) async {
    final data = await _client.getSigned(
      '$basePath/get_spring_log_data/stype',
      query: {'project_name': name, 'log_file': file},
    );
    return _messageValue(data)?.toString() ?? '';
  }

  /// 已安装的 JDK 列表。
  Future<List<BaotaJdk>> getJdks() async {
    final data = await _client.getSigned('$basePath/get_system_info/stype');
    Object? raw = data;
    if (raw is Map) raw = raw['data'] ?? raw['msg'];
    final info = raw is Map ? raw['jdk_info'] : null;
    return BaotaJdk.listFromJson(info);
  }

  /// 将已有 jar 包创建为 Spring Boot 项目。
  ///
  /// `jdkPath` 传 `java` 可执行文件路径；面板要求启动命令包含完整路径。
  Future<void> createSpringBootProject({
    required String name,
    required String jarPath,
    required String jdkPath,
    String runUser = 'root',
    String remark = '',
    int? port,
    List<String> domains = const [],
    String proxyPath = '/',
  }) async {
    final home = jdkPath.replaceFirst(RegExp(r'/bin/java$'), '');
    final payload = <String, dynamic>{
      'project_name': name,
      'project_jar': jarPath,
      'project_jdk': home,
      'run_user': runUser,
      'project_cmd': '$jdkPath -jar $jarPath',
      if (domains.isNotEmpty) 'domains': domains,
      if (port != null && port > 0) 'port': port,
      if (remark.trim().isNotEmpty) 'project_ps': remark.trim(),
      if (proxyPath.trim().isNotEmpty) 'proxy_path': proxyPath.trim(),
    };
    final data = await _client.post(
      '$basePath/create_spring_boot_project/stype',
      {'data': jsonEncode(payload)},
      true,
    );
    if (data is Map && data['status'] == false) {
      final message = '${data['msg'] ?? data['message'] ?? ''}'.trim();
      throw BaotaException(
        BaotaFailureKind.business,
        message.isEmpty ? '面板未确认创建结果' : message,
      );
    }
  }

  Future<void> _operate(String action, String name) async {
    final data = await _client.getSigned(
      '$basePath/$action/stype',
      query: {'project_name': name},
    );
    if (data is Map && data['status'] == false) {
      final message = '${data['msg'] ?? data['message'] ?? ''}'.trim();
      throw BaotaException(
        BaotaFailureKind.business,
        message.isEmpty ? '面板未确认操作结果' : message,
      );
    }
  }

  static Object? _messageValue(Object? data) {
    if (data is Map) return data['msg'] ?? data;
    return data;
  }

  static Map<String, dynamic>? _messageMap(Object? data) {
    if (data is! Map) return null;
    final msg = data['msg'];
    if (msg is Map) return Map<String, dynamic>.from(msg);
    return Map<String, dynamic>.from(data);
  }

  static Map<String, String> _stringMap(Object? data) {
    if (data is! Map) return const {};
    return {
      for (final entry in data.entries)
        '${entry.key}': entry.value is Map || entry.value is List
            ? ''
            : '${entry.value}',
    }..removeWhere((key, value) => value.isEmpty);
  }
}
