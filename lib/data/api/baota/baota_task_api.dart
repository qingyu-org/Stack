import '../../../core/network/baota_client.dart';
import '../../../core/network/network_exceptions.dart';
import '../../dto/baota/baota_extra_dtos.dart';

/// 面板后台任务队列（安装、备份、升级等异步操作）。
class BaotaTaskApi {
  const BaotaTaskApi(this._client);

  final BaotaClient _client;

  static const taskPath = '/task';
  static const filesPath = '/files';
  static const dataPath = '/data';

  /// 查询后台任务。
  ///
  /// 宝塔的 `get_task_lists` 只能按单个状态过滤：`0` 排队、`-1` 执行中、
  /// `1` 已结束。有的参考实现用 `-3` 表示“全部”，但正式面板并不保证每个
  /// 版本都支持，传错时任务会被过滤掉，界面就显示“任务队列为空”。
  ///
  /// [statuses] 为 null 时读面板默认列表（最多 10 条、按 id 升序）；需要
  /// 精确结果时按状态逐个查询再合并。
  Future<List<BaotaBackgroundTask>> listTasks({List<int>? statuses}) async {
    final merged = <String, BaotaBackgroundTask>{};
    final filters = statuses ?? const <int>[];
    if (filters.isEmpty) {
      final data = await _postTask({'action': 'get_task_lists'});
      for (final task in BaotaBackgroundTask.listFromJson(data)) {
        merged[_keyOf(task)] = task;
      }
    } else {
      for (final status in filters) {
        final data = await _postTask({
          'action': 'get_task_lists',
          'status': status,
        });
        for (final task in BaotaBackgroundTask.listFromJson(data)) {
          merged[_keyOf(task)] = task;
        }
      }
    }
    final tasks = merged.values.toList();
    tasks.sort((a, b) {
      final left = int.tryParse(a.id);
      final right = int.tryParse(b.id);
      if (left == null || right == null) return a.id.compareTo(b.id);
      return left.compareTo(right);
    });
    return tasks;
  }

  /// 排队中、执行中和刚结束（`1`）的任务。
  ///
  /// 安装脚本结束后宝塔会把任务状态改成 `1`，它不再属于活动队列；把
  /// “已结束”一并读出来，才能靠 id 找到本次安装的真实结果和日志。
  Future<List<BaotaBackgroundTask>> listRecentTasks() =>
      listTasks(statuses: const [0, -1, 1]);

  static String _keyOf(BaotaBackgroundTask task) =>
      task.id.isEmpty ? '${task.name}|${task.addTime}|${task.status}' : task.id;

  Future<dynamic> _postTask(Map<String, Object?> params) async {
    // 任务队列不会用 `status` 承载数据：`status:false` 只可能是“暂无任务”、
    // 鉴权失败或接口不存在。只有明确的“暂无任务”才当成空队列，否则安静
    // 安装后查看队列会误显示“任务队列为空”。
    try {
      return await _client.post(taskPath, params, true);
    } on ApiBusinessException catch (error) {
      if (_looksEmpty(error.message)) return const <Object?>[];
      rethrow;
    }
  }

  /// `/files` 的读接口：明确的“没有任务/没有日志”当成空结果，其余错误照常抛。
  Future<dynamic> _postFiles(Map<String, Object?> params) async {
    try {
      return await _client.post(filesPath, params, true);
    } on ApiBusinessException catch (error) {
      if (_looksEmpty(error.message)) return null;
      rethrow;
    }
  }

  /// `/data` 的任务记录表：同样把“没有数据”当成空列表。
  Future<dynamic> _postData(Map<String, Object?> params) async {
    try {
      return await _client.post(dataPath, params, true);
    } on ApiBusinessException catch (error) {
      if (_looksEmpty(error.message)) return const <Object?>[];
      rethrow;
    }
  }

  static bool _looksEmpty(String message) {
    final text = message.toLowerCase();
    return text.contains('暂无') ||
        text.contains('没有任务') ||
        text.contains('没有数据') ||
        text.contains('没有日志') ||
        text.contains('为空') ||
        text.contains('not found') ||
        text.contains('no task') ||
        text.contains('empty');
  }

  /// 按任务 id 查询任务（包含已经结束的任务及其日志）。
  Future<BaotaBackgroundTask?> findTask(String id) async {
    final target = id.trim();
    if (target.isEmpty) return null;
    final data = await _postTask({
      'action': 'get_task_lists',
      'task_id': target,
    });
    final tasks = BaotaBackgroundTask.listFromJson(data);
    for (final task in tasks) {
      if (task.id == target) return task;
    }
    // 面板支持 `task_id` 时只会返回这一条；旧版本忽略该参数，返回的是
    // 默认列表，不能把第一条历史任务当成这次安装的结果。
    return null;
  }

  /// 读取面板当前执行脚本的实时输出（`/files?action=GetTaskSpeed`）。
  ///
  /// 面板 v13 的 `get_task_lists` 对 `/task` 的调用一律返回 `[]`（任务在
  /// 面板“消息盒子”里能看到的，任务接口也读不出来），任务列表只能从
  /// `/data?action=getData&table=tasks` 读，而运行中任务的实时输出只有
  /// 这个接口给出：`execstr` 是正在执行的命令行，`msg` 是脚本输出的尾部，
  /// `isDownload` 标记是否在下载安装包，`task` 是队列里的任务快照。
  ///
  /// 没有任务在执行时面板返回 `status:false` 和“当前没有任务队列在执行”，
  /// 这里当成“没有进度”返回 `null`，而不是当成错误。
  Future<BaotaTaskProgress?> getTaskSpeed() async {
    final data = await _postFiles({'action': 'GetTaskSpeed'});
    final map = data is Map ? Map<String, dynamic>.from(data) : null;
    if (map == null) return null;
    if (map['status'] == false || map['status'] == 'false') return null;
    final name = '${map['name'] ?? ''}'.trim();
    final message = _textOf(map['msg']);
    final tasks = BaotaBackgroundTask.listFromJson(map['task']);
    if (name.isEmpty && message.isEmpty && tasks.isEmpty) return null;
    return BaotaTaskProgress(
      name: name,
      execString: '${map['execstr'] ?? ''}'.trim(),
      log: message,
      isDownloading: map['isDownload'] == true,
      tasks: tasks,
    );
  }

  /// 读取后台任务记录（`/data?action=getData&table=tasks`）。
  ///
  /// 字段与 `get_task_lists` 不同：`status` 为 `0` / `-1` / `1`，
  /// `addtime` 是创建时间，`start` / `end` 是 Unix 秒。返回按 id 倒序，
  /// 最新任务在前；[limit] 用于限制条数，避免一次拉太多历史任务。
  Future<List<BaotaBackgroundTask>> listTaskRecords({int limit = 20}) async {
    final data = await _postData({
      'action': 'getData',
      'table': 'tasks',
      'p': 1,
      'limit': limit,
    });
    final tasks = BaotaBackgroundTask.listFromJson(data);
    tasks.sort((a, b) {
      final left = int.tryParse(a.id) ?? 0;
      final right = int.tryParse(b.id) ?? 0;
      return right.compareTo(left);
    });
    return tasks;
  }

  /// 读取面板当前执行脚本的日志尾部（`/files?action=GetExecShellMsg`）。
  ///
  /// 面板把安装脚本的完整输出写到自己的执行日志里，任务接口给的 `log`
  /// 只有命令行本身，长脚本（MySQL 编译要几十分钟）必须靠这个日志看进度。
  /// 没有日志或面板返回 `FILE_SHELL_EMPTY` 时返回 `null`。
  Future<String?> getExecShellMsg() async {
    final data = await _postFiles({'action': 'GetExecShellMsg'});
    if (data is String) {
      final text = data.trim();
      if (text.isEmpty || text == 'FILE_SHELL_EMPTY') return null;
      return text;
    }
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      final msg = map['msg'];
      if (msg is String) {
        final text = msg.trim();
        return text.isEmpty ? null : text;
      }
      if (msg is List) {
        final text = _textOf(msg);
        return text.isEmpty ? null : text;
      }
      for (final key in const ['log', 'data', 'content']) {
        final value = map[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }
    return null;
  }

  static String _textOf(Object? value) {
    if (value is String) return value.trim();
    if (value is List) {
      return value
          .map((line) => '$line')
          .where((line) => line.trim().isNotEmpty)
          .join('\n')
          .trim();
    }
    return '';
  }
}

/// `GetTaskSpeed` 的运行中任务快照。
class BaotaTaskProgress {
  const BaotaTaskProgress({
    this.name = '',
    this.execString = '',
    this.log = '',
    this.isDownloading = false,
    this.tasks = const [],
  });

  final String name;

  /// 正在执行的命令行，如 `install_soft.sh 3 install mysql 73`。
  final String execString;

  /// 脚本输出尾部（面板只保留最后一段）。
  final String log;
  final bool isDownloading;

  /// 队列里的任务（通常只有一条，带 id 与状态）。
  final List<BaotaBackgroundTask> tasks;

  /// 运行中的任务 id；面板没给任务时为空。
  String get taskId => tasks.isEmpty ? '' : tasks.first.id;

  /// 面板只回任务快照、没有输出时的兜底日志行。
  String get summary => execString.isEmpty ? name : '$name\n$execString';
}
