import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_plugin_dto.dart';

/// 插件安装请求被面板接受后的下一步动作。
enum BaotaPluginInstallOutcome {
  /// 面板报告插件已经安装，没有提交新的安装请求。
  alreadyInstalled,

  /// 面板创建了后台安装任务（软件类插件，如 MySQL）。
  queued,

  /// 面板已下载并解压插件包，需要再调用 `input_package` 执行安装脚本。
  packageReady,

  /// 面板在本次请求内直接完成安装（部分旧版本/同步安装插件）。
  completed,
}

/// 安装插件的结果：面板返回的提示消息、本次安装的版本和后续动作。
class BaotaPluginInstallResult {
  const BaotaPluginInstallResult({
    required this.outcome,
    this.message,
    this.version = '',
    this.minVersion = '',
    this.pluginName = '',
    this.tmpPath = '',
    this.installOpt = 'i',
    this.taskId = '',
  });

  final BaotaPluginInstallOutcome outcome;
  final String? message;
  final String version;
  final String minVersion;

  /// 插件包安装时的内部插件名（面板返回的 `name`）。
  final String pluginName;

  /// `input_package` 需要的解压目录。
  final String tmpPath;

  /// `i` 安装、`r` 修复、`u` 升级。
  final String installOpt;

  /// 面板返回的后台任务 id（`msg_id`）；同步安装时为面板会话 id，查不到任务。
  final String taskId;

  bool get started =>
      outcome == BaotaPluginInstallOutcome.queued ||
      outcome == BaotaPluginInstallOutcome.packageReady ||
      outcome == BaotaPluginInstallOutcome.completed;

  bool get alreadyInstalled =>
      outcome == BaotaPluginInstallOutcome.alreadyInstalled;

  bool get queued => outcome == BaotaPluginInstallOutcome.queued;

  bool get completed => outcome == BaotaPluginInstallOutcome.completed;

  bool get needsInputPackage =>
      outcome == BaotaPluginInstallOutcome.packageReady &&
      tmpPath.trim().isNotEmpty;
}

/// 宝塔软件商店插件接口。
///
/// 插件是否安装不能只看 `get_index_list`（它只返回首页快捷插件），
/// 这里用 `get_soft_find` 按插件名查询，返回 `setup` 标记真实安装状态。
class BaotaPluginApi {
  const BaotaPluginApi(this._client);

  final BaotaClient _client;

  static const pluginPath = '/plugin';

  Future<BaotaPluginInfo?> find(String name) async {
    final data = await _client.post(pluginPath, {
      'action': 'get_soft_find',
      'sName': name,
    });
    // 未找到插件时面板直接返回 false；部分版本返回空对象。
    if (data == null || data == false) return null;
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    final payload = map['msg'] is Map
        ? Map<String, dynamic>.from(map['msg'] as Map)
        : map;
    final hasPluginFields =
        payload.containsKey('name') ||
        payload.containsKey('setup') ||
        payload.containsKey('versions');
    if (!hasPluginFields) {
      // 这里才是接口层失败：例如面板未绑定账号导致云端插件列表不可用。
      // 注意不能把插件自身的 `status`（运行状态）当成失败——未安装的插件
      // 也会带 `status: false` 和完整的 `name/setup/versions` 字段。
      final status = map['status'];
      final failed = status == false || status == 'false' || status == 0;
      if (!failed) return null;
      final message = map['msg']?.toString().trim() ?? '';
      if (message.isEmpty || _isMissingMessage(message)) return null;
      throw BaotaPluginException(message);
    }
    return BaotaPluginInfo.fromJson(name, payload);
  }

  /// 安装插件。
  ///
  /// 已安装时直接返回，避免重复调用安装脚本。宝塔根据插件类型走两条路径：
  /// - 软件类（MySQL/Nginx/PHP 等）：创建后台任务，返回 `msg_id`；
  /// - 插件包类：下载并解压插件包，返回包含 `tmp_path` 的结果，调用方
  ///   还需要再调用 [inputPackage] 执行安装脚本。
  ///
  /// [version] 是用户选择的版本号（如 MySQL 的 `8.0`），[minVersion] 必须
  /// 与该版本配对，因为安装脚本按它区分版本。
  Future<BaotaPluginInstallResult> install(
    String name, {
    String version = '',
    String minVersion = '',
  }) async {
    final info = await find(name);
    if (info == null) {
      throw const BaotaPluginException('插件不存在或当前账号无权限');
    }
    if (info.installed) {
      return BaotaPluginInstallResult(
        outcome: BaotaPluginInstallOutcome.alreadyInstalled,
        version: version.isEmpty ? info.installedVersion : version,
      );
    }
    final requestedVersion = version.trim();
    final requestedMinVersion = minVersion.trim();
    if (requestedVersion.isEmpty && requestedMinVersion.isNotEmpty) {
      throw const BaotaPluginException('缺少插件版本号，请刷新插件信息后重新选择');
    }
    BaotaPluginVersion? target;
    if (requestedVersion.isNotEmpty) {
      for (final item in info.selectableVersions) {
        if (item.version == requestedVersion &&
            (requestedMinVersion.isEmpty ||
                item.minVersion == requestedMinVersion)) {
          target = item;
          break;
        }
      }
      if (target == null) {
        throw BaotaPluginException('所选版本 $requestedVersion 已不可用，请刷新插件信息后重新选择');
      }
    } else {
      final selectable = info.selectableVersions;
      target = selectable.isEmpty ? null : selectable.first;
    }
    if (target == null) {
      throw const BaotaPluginException('未找到可安装的插件版本');
    }
    final installVersion = target.version;
    final installMinVersion = target.minVersion;
    if (installVersion.isEmpty) {
      throw const BaotaPluginException('未找到可安装的插件版本');
    }
    // 面板拒绝的是“没有与当前面板版本匹配的安装包”，这是面板/插件包版本
    // 问题，不是网络或权限问题；提前给出可操作的提示。
    if (!target.isCompatibleWith(info.panelVersion)) {
      throw BaotaPluginException(
        '当前的宝塔面板版本与插件版本不匹配：插件要求面板 ${target.requiredPanelVersion} '
        '及以上，当前为 ${info.panelVersion}。请先在面板中更新面板版本，'
        '或改用面板软件商店给出的其他版本。',
      );
    }
    if (info.hasIncompatibleVersions) {
      throw BaotaPluginException(
        '面板没有给出适用于当前面板版本（${info.panelVersion}）的插件安装包，'
        '请先在面板中更新面板版本后重试。',
      );
    }
    // type=1 是极速安装，type=0 是编译安装；下载/解压类插件不使用该字段。
    final result = await _client.post(pluginPath, {
      'action': 'install_plugin',
      'sName': name,
      'version': installVersion,
      if (installMinVersion.isNotEmpty) 'min_version': installMinVersion,
      'type': '1',
    }, true);
    final message = _messageOf(result);
    // 部分面板用 status:true 返回业务失败原因（如“磁盘空间不足”“请先绑定账号”），
    // 不能把它当成安装已开始。
    if (_looksLikeRejection(message)) {
      throw BaotaPluginException(message!);
    }
    final map = result is Map ? Map<String, dynamic>.from(result) : null;
    final payload = map != null && map['msg'] is Map
        ? Map<String, dynamic>.from(map['msg'] as Map)
        : (map ?? const <String, dynamic>{});
    final tmpPath = _firstString(payload, const ['tmp_path', 'tmpPath']) ?? '';
    if (tmpPath.isNotEmpty) {
      return BaotaPluginInstallResult(
        outcome: BaotaPluginInstallOutcome.packageReady,
        message: message,
        version: installVersion,
        minVersion: installMinVersion,
        pluginName:
            _firstString(payload, const ['name', 'plugin_name']) ?? name,
        tmpPath: tmpPath,
        installOpt:
            _firstString(payload, const ['install_opt', 'installOpt']) ?? 'i',
      );
    }
    final msgId = map?['msg_id'];
    final taskId =
        msgId == null ||
            msgId.toString().trim().isEmpty ||
            msgId.toString().trim() == 'null'
        ? ''
        : msgId.toString().trim();
    final hasMsgId = taskId.isNotEmpty;
    if (hasMsgId || _looksQueued(message) || !_looksCompleted(message)) {
      return BaotaPluginInstallResult(
        outcome: BaotaPluginInstallOutcome.queued,
        message: message,
        version: installVersion,
        minVersion: installMinVersion,
        pluginName: name,
        taskId: taskId,
      );
    }
    return BaotaPluginInstallResult(
      outcome: BaotaPluginInstallOutcome.completed,
      message: message,
      version: installVersion,
      minVersion: installMinVersion,
      pluginName: name,
    );
  }

  /// 执行插件包里的安装脚本（`install_plugin` 返回 `tmp_path` 后的第二步）。
  ///
  /// 面板会同步执行 `install.sh`，直到脚本结束才返回，所以使用较长超时。
  /// 失败时面板返回的 `msg` 里会带最后约 30 行日志。
  Future<String> inputPackage({
    required String pluginName,
    required String tmpPath,
    String installOpt = 'i',
  }) async {
    if (pluginName.trim().isEmpty) {
      throw const BaotaPluginException('插件名称为空，无法安装');
    }
    if (tmpPath.trim().isEmpty) {
      throw const BaotaPluginException('插件包临时目录为空，无法安装');
    }
    final opt = installOpt.trim().isEmpty ? 'i' : installOpt.trim();
    final result = await _client.postWithTimeout(
      pluginPath,
      {
        'action': 'input_package',
        'tmp_path': tmpPath,
        'plugin_name': pluginName,
        'install_opt': opt,
      },
      failOnStatusFalse: true,
      timeout: const Duration(minutes: 10),
    );
    final message = _messageOf(result) ?? '';
    if (_looksLikeRejection(message)) {
      throw BaotaPluginException(message);
    }
    return message;
  }

  /// 查询插件包下载进度；不在下载阶段时返回 `null`。
  Future<BaotaPluginDownloadSpeed?> downloadSpeed(String pluginName) async {
    final data = await _client.post(pluginPath, {
      'action': 'get_download_speed',
      'plugin_name': pluginName,
    });
    return BaotaPluginDownloadSpeed.fromJson(data);
  }

  /// 卸载插件。面板会执行插件的卸载脚本并删除插件目录。
  Future<void> uninstall(String name) async {
    await _client.post(pluginPath, {
      'action': 'uninstall_plugin',
      'sName': name,
    }, true);
  }

  static bool _isMissingMessage(String message) {
    final text = message.toLowerCase();
    return text.contains('不存在') ||
        text.contains('找不到') ||
        text.contains('未安装') ||
        text.contains('not found') ||
        text.contains('no such') ||
        text.contains('not exist');
  }

  static bool _looksQueued(String? message) {
    if (message == null || message.isEmpty) return false;
    final text = message.toLowerCase();
    return text.contains('队列') ||
        text.contains('queue') ||
        text.contains('任务') ||
        text.contains('task');
  }

  static bool _looksCompleted(String? message) {
    if (message == null || message.isEmpty) return false;
    final text = message.toLowerCase();
    return text.contains('成功') ||
        text.contains('完成') ||
        text.contains('success') ||
        text.contains('complete') ||
        text.contains('installed');
  }

  static String? _firstString(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value == null) continue;
      final text = '$value'.trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  static bool _looksLikeRejection(String? message) {
    if (message == null || message.isEmpty) return false;
    final text = message.toLowerCase();
    for (final keyword in const [
      '失败',
      '错误',
      '异常',
      '无法',
      '不能',
      '拒绝',
      '未绑定',
      '失效',
      '请先',
      '不支持',
      '不存在',
      '未找到',
      '不足',
      '禁止',
      'fail',
      'error',
      'denied',
      'reject',
      'not support',
      'not found',
      'cannot',
      'unable',
    ]) {
      if (text.contains(keyword)) return true;
    }
    return false;
  }

  static String? _messageOf(dynamic result) {
    if (result is String) {
      final message = result.trim();
      return message.isEmpty ? null : message;
    }
    if (result is! Map) return null;
    for (final key in ['msg', 'message', 'error']) {
      final value = result[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }
}

/// 把面板返回的 HTML 日志片段（`<pre>...</pre><br>` 等）转换为可读文本。
String baotaCleanInstallMessage(Object? error) {
  String text;
  if (error is ApiBusinessException) {
    text = error.message;
  } else if (error is BaotaException) {
    text = error.message;
  } else if (error is BaotaPluginException) {
    text = error.message;
  } else {
    text = '$error';
  }
  return text
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(?:p|div|pre|li|tr)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

class BaotaPluginException implements Exception {
  const BaotaPluginException(this.message);

  final String message;

  @override
  String toString() => message;
}
