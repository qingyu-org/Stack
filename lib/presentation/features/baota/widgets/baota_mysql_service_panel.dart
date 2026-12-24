import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/generated/app_localizations.dart';
import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_database_api.dart';
import '../../../../data/api/baota/baota_plugin_api.dart';
import '../../../../data/api/baota/baota_task_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../../data/dto/baota/baota_plugin_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_action_picker_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_picker.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';

/// 安装任务自动刷新的间隔。
const _installPollInterval = Duration(seconds: 2);

/// 宝塔 MySQL 服务面板：未安装时提供安装入口，已安装时提供启动/停止/重启。
class BaotaMysqlServicePanel extends ConsumerStatefulWidget {
  const BaotaMysqlServicePanel({
    super.key,
    required this.serverId,
    this.onChanged,
    this.onOpenTasks,
  });

  final int serverId;

  /// 安装或启停成功后回调，供当前页刷新自身数据。
  final VoidCallback? onChanged;

  /// 打开面板后台任务队列，安装进度卡片上的“查看任务”入口。
  final VoidCallback? onOpenTasks;

  @override
  ConsumerState<BaotaMysqlServicePanel> createState() =>
      _BaotaMysqlServicePanelState();
}

class _BaotaMysqlServicePanelState
    extends ConsumerState<BaotaMysqlServicePanel> {
  String? _action;
  BaotaPluginVersion? _selectedVersion;
  bool _polling = false;
  Timer? _pollTimer;

  /// 最近一次安装失败的原因（面板日志尾部），展示在安装卡片上。
  String? _lastError;

  /// 已经提示过结果的任务 id，避免轮询重复弹提示。
  final Set<String> _notifiedTasks = {};

  /// 面板接受请求后，等多久仍看不到任务才判定“没有排队”。
  static const _queuedGrace = Duration(seconds: 20);

  /// 安装任务最后一次写入日志之后，至少再等多久才读取一次最终日志。
  ///
  /// 面板按行写日志文件，任务刚结束时直接读会拿到写了一半的内容。
  static const _logSettleDelay = Duration(seconds: 5);

  /// 安装请求最长等待时间：超过后不再把它当成“正在安装”。
  static const _requestLifetime = Duration(minutes: 30);

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
    super.dispose();
  }

  void _syncPollTimer(bool shouldPoll) {
    if (!mounted) return;
    if (shouldPoll && _pollTimer == null) {
      _pollTimer = Timer.periodic(
        _installPollInterval,
        (_) => _pollInstallProgress(),
      );
    } else if (!shouldPoll && _pollTimer != null) {
      _pollTimer!.cancel();
      _pollTimer = null;
    }
  }

  Future<BaotaDatabaseApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaDatabaseApi(client);
  }

  void _refreshAfterInstall() {
    ref.invalidate(baotaBackgroundTasksProvider(widget.serverId));
    ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
    ref.invalidate(baotaDatabasesProvider(widget.serverId));
    ref.invalidate(
      baotaPluginProvider((serverId: widget.serverId, name: 'mysql')),
    );
  }

  /// 轮询安装进度：刷新任务队列、服务状态与 MySQL 插件信息，确认任务
  /// 是否还在执行，以及面板是否已经真正装好。
  ///
  /// 面板的任务队列只负责展示，安装结果以服务状态（`GetConcifInfo`）、
  /// 插件状态（`get_soft_find`）和任务日志三者为依据：
  /// - 队列里找到任务：按任务状态/日志/进度更新；
  /// - 队列里暂时看不到任务（按状态过滤、面板还没入库）：继续等待，
  ///   不能因为“队列为空”就判定安装失败；
  /// - 日志里出现明确失败：报失败，并给出日志原因。
  Future<void> _pollInstallProgress() async {
    if (_polling || !mounted) return;
    _polling = true;
    try {
      final provider = baotaMysqlInstallRequestProvider(widget.serverId);
      final initialRequest = ref.read(provider);
      if (initialRequest == null) {
        ref.invalidate(baotaBackgroundTasksProvider(widget.serverId));
        return;
      }
      ref.invalidate(baotaBackgroundTasksProvider(widget.serverId));
      ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
      ref.invalidate(
        baotaPluginProvider((serverId: widget.serverId, name: 'mysql')),
      );
      List<BaotaBackgroundTask> tasks = const [];
      try {
        tasks = await ref.read(
          baotaBackgroundTasksProvider(widget.serverId).future,
        );
      } catch (_) {}
      if (!mounted) return;
      final current = ref.read(provider);
      if (current == null) return;
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final installTask = _findInstallTask(tasks, current);
      var next = current;
      if (installTask != null && installTask.id.isNotEmpty) {
        // 记住这次安装对应的任务：任务结束后仍能据此展示结果和日志，
        // 也不会被队列里的历史安装任务顶替。
        next = next.copyWith(
          taskId: installTask.id,
          log: installTask.log.isNotEmpty ? installTask.log : next.log,
        );
      }
      // MySQL 面板的安装脚本由面板同步执行，不会出现在后台任务队列里，
      // 此时 `/tmp/panelShell.pl` 就是唯一的进度来源。
      String? shellLog;
      try {
        shellLog = await BaotaTaskApi(client).getExecShellMsg();
      } catch (_) {}
      // 面板真正在跑的任务由 `GetTaskSpeed` 给出：`msg` 是脚本输出尾部，
      // `task` 是队列快照（带任务 id）。v13 的 get_task_lists 是空的，
      // 没有这一路就永远看不到编译安装的进度。
      BaotaTaskProgress? progress;
      try {
        progress = await BaotaTaskApi(client).getTaskSpeed();
      } catch (_) {}
      if (!mounted) return;
      final live = progress;
      if (live != null && live.taskId.isNotEmpty) {
        next = next.copyWith(taskId: live.taskId);
      }
      final liveLog = live?.log.trim() ?? '';
      final mergedShellLog = _mergeLogs(next.shellLog, liveLog);
      if (mergedShellLog != next.shellLog) {
        next = next.copyWith(log: mergedShellLog);
      }
      // 活动队列里没有找到任务：刷新一次服务与插件状态，面板可能在
      // 没有排队任务的情况下已经完成安装。
      BaotaMysqlServiceState? service;
      BaotaPluginInfo? info;
      try {
        service = await ref.read(
          baotaDatabaseServiceProvider(widget.serverId).future,
        );
      } catch (_) {}
      try {
        info = await ref.read(
          baotaPluginProvider((
            serverId: widget.serverId,
            name: 'mysql',
          )).future,
        );
      } catch (_) {}
      if (!mounted) return;
      if ((service?.installed ?? false) || (info?.installed ?? false)) {
        _finishInstallSuccess(next);
        return;
      }
      final latestAfter = ref.read(provider);
      if (latestAfter == null) return;
      final shell = shellLog?.trim() ?? '';
      // 面板执行日志和 GetTaskSpeed 的输出可能只有一路有内容（编译安装
      // 期间 GetTaskSpeed 一直在更新，安装结束后只剩执行日志），两路合并
      // 后再判断“日志有没有更新”，避免任一路为空就把状态卡住。
      final combined = _mergeLogs(shell, liveLog);
      final hasNewShellLog =
          combined.isNotEmpty && combined != latestAfter.shellLog;
      if (hasNewShellLog) {
        next = next.copyWith(shellLog: combined, shellLogAt: DateTime.now());
      }
      if (next.taskFinishedAt == null &&
          next.activeTaskId.isNotEmpty &&
          installTask == null) {
        next = next.copyWith(taskFinishedAt: DateTime.now());
      }
      // 面板只在任务执行期间能读到进度：任务一旦离队（结束或失败），
      // 等日志稳定下来再按 id 查一次，拿到最终日志和真实结果。
      final settleAt = next.taskFinishedAt;
      if (installTask == null &&
          next.activeTaskId.isNotEmpty &&
          settleAt != null &&
          DateTime.now().difference(settleAt) >= _logSettleDelay) {
        final knownId = next.activeTaskId;
        BaotaBackgroundTask? finished;
        try {
          finished = await BaotaTaskApi(client).findTask(knownId);
        } catch (_) {}
        if (!mounted) return;
        if (finished != null) {
          next = next.copyWith(
            log: finished.log.isNotEmpty ? finished.log : next.log,
          );
          if (finished.isFailed) {
            _finishInstallFailure(
              finished.message.isNotEmpty ? finished.message : next.log,
            );
            return;
          }
          // 任务脚本已经结束（面板状态 `1`）且服务没装好：脚本失败。
          // 连续确认几次再判定，避免服务状态刷新得比脚本晚。
          if (finished.isFinished) {
            final checks = next.finishChecks + 1;
            next = next.copyWith(finishChecks: checks);
            ref.read(provider.notifier).state = next;
            if (checks >= 3) {
              _finishInstallFailure(
                finished.log.isNotEmpty
                    ? finished.log
                    : (next.log.isNotEmpty ? next.log : null),
              );
              return;
            }
          }
        }
      } else if (installTask != null) {
        next = next.copyWith(finishChecks: 0);
      }
      ref.read(provider.notifier).state = next;
      final failedLine = _failureLineOf(next, installTask);
      if (failedLine != null) {
        _finishInstallFailure(failedLine);
        return;
      }
      // 安装已经持续太久，面板既没装好也没有失败日志：不再假装“正在
      // 安装”，让用户重新提交或到面板里查看。
      if (DateTime.now().difference(next.requestedAt) > _requestLifetime) {
        _finishInstallFailure(next.log.isNotEmpty ? next.log : null);
      }
    } finally {
      _polling = false;
    }
  }

  /// 任务日志或面板执行日志里能证明安装失败的一行。
  String? _failureLineOf(
    BaotaMysqlInstallRequest request,
    BaotaBackgroundTask? task,
  ) {
    final taskFailure = task?.failureLine;
    if (taskFailure != null) return taskFailure;
    // 面板同步执行的脚本（下载/安装)输出在面板日志里，失败时同样带
    // “安装失败 / [Error]”之类的行。编译安装失败时脚本会打印带 `[错误]`
    // 的中文行（如 `[错误] MySQL 44 install 失败: ...`），也要识别。
    for (final raw in request.shellLog.split('\n')) {
      final line = raw.trim();
      final lower = line.toLowerCase();
      if (lower.contains('[error]') ||
          lower.contains('error:') ||
          line.contains('[错误]') ||
          line.contains('安装失败') ||
          line.contains('下载失败')) {
        return line;
      }
    }
    return null;
  }

  /// 合并面板执行日志与 `GetTaskSpeed` 的脚本输出。
  ///
  /// 两者内容高度重叠（都是安装脚本的输出），只用其中更完整的一份；
  /// 内容不同时把不重复的后半段接在后面，界面才不会来回跳。
  static String _mergeLogs(String execShell, String taskSpeed) {
    final a = execShell.trim();
    final b = taskSpeed.trim();
    if (a.isEmpty) return b;
    if (b.isEmpty) return a;
    if (a == b) return a;
    if (b.contains(a)) return b;
    if (a.contains(b)) return a;
    return '$a\n$b';
  }

  void _finishInstallSuccess(BaotaMysqlInstallRequest request) {
    if (!mounted) return;
    final l10n = context.l10n;
    _clearInstallRequest();
    setState(() {
      _lastError = null;
    });
    ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
    ref.invalidate(baotaDatabasesProvider(widget.serverId));
    widget.onChanged?.call();
    if (_notifiedTasks.add('ok-${request.taskId}')) {
      showAppSuccessToast(l10n.baota_mysqlInstallSucceeded);
    }
  }

  void _finishInstallFailure(String? detail) {
    if (!mounted) return;
    final l10n = context.l10n;
    _clearInstallRequest();
    widget.onChanged?.call();
    final text = detail == null ? '' : baotaCleanInstallMessage(detail);
    // 失败时把日志留在界面上，用户可以点“刷新”回来再读，而不是只在弹出
    // 的提示里一闪而过。
    setState(() {
      _lastError = text.isEmpty ? null : text;
    });
    showAppErrorToast(
      l10n.baota_mysqlInstallFailed,
      description: text.isEmpty ? null : text,
    );
  }

  void _clearInstallRequest() {
    final provider = baotaMysqlInstallRequestProvider(widget.serverId);
    if (ref.read(provider) != null) {
      ref.read(provider.notifier).state = null;
    }
  }

  /// 读取 MySQL 插件信息（版本列表来自面板的 `versions` 字段）。
  AsyncValue<BaotaPluginInfo?> get _versionInfo => ref.watch(
    baotaPluginProvider((serverId: widget.serverId, name: 'mysql')),
  );

  void _reloadVersions() => ref.invalidate(
    baotaPluginProvider((serverId: widget.serverId, name: 'mysql')),
  );

  Future<void> _pickVersion(BaotaPluginInfo info) async {
    if (_action != null) return;
    final l10n = context.l10n;
    final versions = info.selectableVersions;
    if (versions.isEmpty) {
      if (info.availableVersion.isNotEmpty) await _installMysql(null);
      return;
    }
    final current = _selectedVersion ?? versions.first;
    final picked = await showAppActionPickerSheet<BaotaPluginVersion>(
      context,
      title: l10n.baota_mysqlVersion,
      options: [
        for (final version in versions)
          AppPickerOption(
            value: version,
            label: version.label,
            icon: TablerIcons.database,
          ),
      ],
      selectedValue: current,
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedVersion = picked);
    await _installMysql(picked);
  }

  Future<void> _installMysql(BaotaPluginVersion? version) async {
    if (_action != null) return;
    final l10n = context.l10n;
    final versionLabel = version?.version ?? '';
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_mysqlInstall,
      content: versionLabel.isEmpty
          ? l10n.baota_mysqlInstallConfirm
          : l10n.baota_mysqlVersionConfirm(versionLabel),
      icon: TablerIcons.database_plus,
      confirmText: l10n.baota_mysqlInstall,
    );
    if (!confirmed || !mounted) return;
    setState(() => _action = 'install');
    try {
      final api = await _api();
      final result = await api.installMysql(
        version: version?.version ?? '',
        minVersion: version?.minVersion ?? '',
      );
      if (!mounted) return;
      if (!result.started) {
        showAppSuccessToast(l10n.baota_mysqlAlreadyInstalled);
        return;
      }
      // 面板返回成功只是请求被接受：先记录请求并核对任务队列，不能直接
      // 宣称任务已加入后台队列。
      final now = DateTime.now();
      var baselineTaskId = 0;
      for (final task
          in ref
                  .read(baotaBackgroundTasksProvider(widget.serverId))
                  .valueOrNull ??
              const <BaotaBackgroundTask>[]) {
        final id = int.tryParse(task.id);
        if (id != null && id > baselineTaskId) baselineTaskId = id;
      }
      ref
          .read(baotaMysqlInstallRequestProvider(widget.serverId).notifier)
          .state = BaotaMysqlInstallRequest(
        version: result.version,
        requestedAt: now,
        // 用提交时刻作为基准：只有比它更晚创建的安装任务才属于这次请求。
        since: now,
        baselineTaskId: baselineTaskId > 0 ? '$baselineTaskId' : '',
        panelMessage: result.message?.trim() ?? '',
        pendingTaskId: result.taskId,
      );
      _refreshAfterInstall();
      widget.onChanged?.call();
      final panelMessage = result.message?.trim() ?? '';
      showAppToast(
        l10n.baota_mysqlInstallSubmitted,
        description: panelMessage.isEmpty
            ? l10n.baota_mysqlInstallCheckingHint
            : panelMessage,
      );
    } catch (error) {
      if (!mounted) return;
      final detail = baotaCleanInstallMessage(error);
      showAppErrorToast(
        l10n.baota_operationFailed,
        description: detail.isEmpty ? null : detail,
      );
    } finally {
      if (mounted) setState(() => _action = null);
    }
  }

  Future<void> _operateMysql(String type) async {
    if (_action != null) return;
    final l10n = context.l10n;
    setState(() => _action = type);
    try {
      final api = await _api();
      await api.operateMysql(type);
      if (!mounted) return;
      // ServiceAdmin only acknowledges the command. GetConcifInfo may still
      // report the old state until the daemon finishes transitioning.
      await _waitForMysqlState(type);
      if (!mounted) return;
      ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
      ref.invalidate(baotaDatabasesProvider(widget.serverId));
      widget.onChanged?.call();
      showAppSuccessToast(switch (type) {
        'start' => l10n.baota_envStarted,
        'stop' => l10n.baota_envStopped,
        _ => l10n.baota_envRestarted,
      });
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _action = null);
    }
  }

  Future<void> _waitForMysqlState(String type) async {
    final expectedRunning = type != 'stop';
    const attempts = 10;
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (!mounted) return;
      ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
      try {
        final state = await ref.read(
          baotaDatabaseServiceProvider(widget.serverId).future,
        );
        if (state != null &&
            state.installed &&
            state.running == expectedRunning) {
          return;
        }
      } catch (_) {
        // A later attempt may observe the completed service transition.
      }
      if (attempt + 1 < attempts) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 服务状态变成已安装后清掉等待中的安装请求，避免以后卸载时残留旧状态。
    ref.listen<AsyncValue<BaotaMysqlServiceState?>>(
      baotaDatabaseServiceProvider(widget.serverId),
      (_, next) {
        if (next.valueOrNull?.installed == true) _clearInstallRequest();
      },
    );
    final state = ref
        .watch(baotaDatabaseServiceProvider(widget.serverId))
        .valueOrNull;
    if (state == null) return const SizedBox.shrink();
    final request = ref.watch(
      baotaMysqlInstallRequestProvider(widget.serverId),
    );
    final taskState = ref.watch(baotaBackgroundTasksProvider(widget.serverId));
    final activeTasks = taskState.valueOrNull;
    final activeTask = _findInstallTask(activeTasks, request);
    final hasActiveMysqlTask = _findInstallTask(activeTasks, null) != null;
    final installTask = activeTask;
    if (request != null &&
        installTask != null &&
        installTask.id.isNotEmpty &&
        request.taskId != installTask.id) {
      // 记住这次请求匹配到的任务，任务结束后仍能据此展示结果，也不会
      // 被任务队列里的历史任务顶替。
      final matchedId = installTask.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final provider = baotaMysqlInstallRequestProvider(widget.serverId);
        final current = ref.read(provider);
        if (current == null || current.taskId == matchedId) return;
        ref.read(provider.notifier).state = current.copyWith(taskId: matchedId);
      });
    }
    if (state.installed) {
      if (request != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _clearInstallRequest();
        });
      }
      return _MysqlServiceCard(
        running: state.running,
        version: _installedVersion,
        busyAction: _action,
        onOperate: _operateMysql,
      );
    }
    // 只要还有安装请求或面板里有执行的 MySQL 安装任务，就每 2 秒刷新
    // 任务队列、服务状态与日志。
    final shouldPoll = request != null || hasActiveMysqlTask;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _syncPollTimer(shouldPoll),
    );
    // 面板 200 只说接口成功，并不保证排了任务：MySQL 面板是同步执行安装
    // 脚本的，队列会一直是空的。超过等待窗口后不再说“没有任务”，而是把
    // 它当成正在后台安装，继续读日志、核对服务状态。
    final notQueued =
        request != null &&
        installTask == null &&
        request.activeTaskId.isEmpty &&
        DateTime.now().difference(request.requestedAt) > _queuedGrace &&
        request.shellLog.isEmpty &&
        taskState.hasError &&
        !request.isPending;
    // 队列读不到（接口失败）时才改用面板日志展示进度；队列能读、只是这次
    // 安装还没入队时，继续显示“等待面板排队”，而不是把旧日志当成进度。
    final runningInPanel =
        request != null &&
        installTask == null &&
        taskState.hasError &&
        DateTime.now().difference(request.requestedAt) > _queuedGrace;
    final requestedVersion = request?.version ?? '';
    final info = _versionInfo.valueOrNull;
    final versions = info?.selectableVersions ?? const <BaotaPluginVersion>[];
    // 面板自己执行的安装没有队列任务，或队列读不到时，用面板日志拼一个
    // 只读进度：只要日志还在更新就是仍在安装；日志停了 20 秒后还要给结果
    // 确认留出一段时间，避免安装刚结束就跳回“可安装”。
    final shellFresh =
        request != null &&
        request.shellLogAt != null &&
        DateTime.now().difference(request.shellLogAt!) < _queuedGrace;
    final panelLogTask =
        request != null &&
            request.shellLog.isNotEmpty &&
            (request.isPending || shellFresh) &&
            (installTask == null || installTask.status.trim().isEmpty) &&
            (taskState.hasError || shellFresh)
        ? BaotaBackgroundTask(
            id: request.activeTaskId,
            name: '安装[mysql-${request.version}]',
            status: '-1',
            message: request.panelMessage,
            log: request.shellLog,
          )
        : null;
    // 任务已经离开活动队列，但服务/插件状态还未刷新成已安装时，继续把
    // 进度卡片留在页面上（带最后一段日志），避免用户误以为可以重复安装。
    final verifyingTask =
        panelLogTask ??
        (request != null && installTask == null && request.taskId.isNotEmpty
            ? BaotaBackgroundTask(
                id: request.taskId,
                name: '安装[mysql-${request.version}]',
                status: '-1',
                message: request.panelMessage,
                log: request.log,
              )
            : null);
    final displayTask = installTask ?? verifyingTask;
    return _MysqlInstallCard(
      busy: _action != null,
      versionsLoading: _versionInfo.isLoading,
      versions: versions,
      selectedVersion:
          _selectedVersion ?? (versions.isEmpty ? null : versions.first),
      versionError: _versionInfo.hasError ? _versionInfo.error : null,
      task: displayTask,
      taskVersion: displayTask != null ? requestedVersion : '',
      notQueued: notQueued,
      runningInPanel: runningInPanel,
      request: request,
      requestedVersion: requestedVersion,
      panelMessage: request?.panelMessage ?? '',
      lastError: _lastError,
      onInstall: info == null ? null : () => _pickVersion(info),
      onRetryVersions: _reloadVersions,
      onRefreshTask: _refreshAfterInstall,
      onOpenTasks: widget.onOpenTasks,
    );
  }

  String get _installedVersion =>
      _versionInfo.valueOrNull?.installedVersion ?? '';

  /// 在任务队列里找本次 MySQL 安装对应的任务；启动/停止等操作类任务不算。
  ///
  /// 已结束（面板状态 `1`）的任务同样参与匹配：安装脚本跑完后面板就把它
  /// 移出活动队列，只有找到它才能读到最终日志，并判断安装是否真的成功。
  /// 没有本次请求时只认仍在排队/执行的任务，避免把历史安装任务当成现在
  /// 正在进行的安装。
  BaotaBackgroundTask? _findInstallTask(
    List<BaotaBackgroundTask>? tasks,
    BaotaMysqlInstallRequest? request,
  ) {
    if (tasks == null) return null;
    final pool = request == null
        ? [
            for (final task in tasks)
              if (task.isActive) task,
          ]
        : [
            for (final task in tasks)
              if (task.isActive || task.isFinished) task,
          ];
    final matchable = [...pool];
    if (request != null) {
      for (final task in matchable) {
        if (request.taskId.isNotEmpty && task.id == request.taskId) return task;
        if (request.pendingTaskId.isNotEmpty &&
            task.id == request.pendingTaskId) {
          return task;
        }
      }
    }
    final candidates = <BaotaBackgroundTask>[];
    for (final task in pool) {
      final text = task.searchableText;
      if (!text.contains('mysql') && !text.contains('mariadb')) continue;
      final installLike = text.contains('install') || text.contains('安装');
      if (!installLike) continue;
      candidates.add(task);
    }
    if (candidates.isEmpty) return null;
    if (request == null) return candidates.first;
    // 面板还没把任务 id 返回给调用方时，按“比提交时刻更晚创建”匹配；
    // 解析不出创建时间就按 id 比基线大。
    final since = request.since;
    if (since != null) {
      for (final task in candidates) {
        final created = task.createdAtOrNull;
        if (created != null && !created.isBefore(since)) return task;
      }
    }
    final baseline = int.tryParse(request.baselineTaskId) ?? 0;
    for (final task in candidates) {
      final id = int.tryParse(task.id);
      if (id != null && id > baseline) return task;
    }
    // 时间/ID 都不可比时才退回队列顺序，保证任务卡片不至于一直空着。
    return candidates.first;
  }
}

/// 未安装 MySQL 时展示：版本选择、安装按钮，以及安装任务实时进度。
class _MysqlInstallCard extends StatelessWidget {
  const _MysqlInstallCard({
    required this.busy,
    required this.versionsLoading,
    required this.versions,
    required this.selectedVersion,
    required this.versionError,
    required this.task,
    required this.taskVersion,
    required this.notQueued,
    required this.runningInPanel,
    required this.request,
    required this.requestedVersion,
    required this.panelMessage,
    required this.lastError,
    required this.onInstall,
    required this.onRetryVersions,
    required this.onRefreshTask,
    required this.onOpenTasks,
  });

  final bool busy;
  final bool versionsLoading;

  /// 面板返回的可安装版本；为空时安装面板默认版本。
  final List<BaotaPluginVersion> versions;
  final BaotaPluginVersion? selectedVersion;

  /// 读取版本列表失败时的错误。
  final Object? versionError;

  /// 正在进行的 MySQL 安装任务；没有匹配任务时展示“等待任务出现”。
  final BaotaBackgroundTask? task;
  final String taskVersion;

  /// 面板接受了安装请求，但队列里一直没有对应任务。
  final bool notQueued;

  /// 面板正在同步安装（队列里没有任务，但安装已经进行了一段时间）。
  final bool runningInPanel;

  /// 本次安装请求，用于展示已等待时间与面板安装日志。
  final BaotaMysqlInstallRequest? request;

  /// 最近一次提交的版本号；有进度时显示在状态文字里，等待时用于按钮文案。
  final String requestedVersion;

  /// 面板对安装请求的原始返回消息。
  final String panelMessage;

  /// 上一次安装失败的原因（面板日志尾部）；为空时不展示。
  final String? lastError;
  final VoidCallback? onInstall;
  final VoidCallback onRetryVersions;
  final VoidCallback onRefreshTask;
  final VoidCallback? onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = CupertinoColors.systemBlue.resolveFrom(context);
    final request = this.request;
    final log = (request?.shellLog ?? '').trim().isNotEmpty
        ? request!.shellLog.trim()
        : (request?.log ?? '').trim();
    // 面板在后台同步安装：任务队列里没有任务，但仍要显示进度与日志。
    final panelProgress =
        task == null && runningInPanel && (request?.version ?? '').isNotEmpty;
    // 面板把安装交给了外部脚本：任务队列为空，日志却有内容。
    final panelLogActive = task == null && log.isNotEmpty;
    final installing = task != null || panelProgress;
    // 有进度时显示进度条；请求已提交但还没出现在队列里时显示等待提示，
    // 过了等待窗口仍没有任务则说明原因（notQueued）。
    // 面板接管安装后按钮直接禁用，避免重复提交。
    final locked = installing || panelLogActive;
    final waiting = !locked && (requestedVersion.isNotEmpty || notQueued);
    return PanelListCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  installing ? TablerIcons.download : TablerIcons.database,
                  size: 19,
                  color: color,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      installing
                          ? (task != null && taskVersion.isEmpty
                                ? l10n.baota_mysqlInstalling
                                : l10n.baota_mysqlInstallingVersion(
                                    task != null
                                        ? taskVersion
                                        : requestedVersion,
                                  ))
                          : !waiting
                          ? l10n.baota_databaseServiceUnavailable
                          : notQueued
                          ? l10n.baota_mysqlInstallNotQueued
                          : (requestedVersion.isEmpty
                                ? l10n.baota_mysqlInstalling
                                : l10n.baota_mysqlInstallingVersion(
                                    requestedVersion,
                                  )),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.label(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      task != null
                          ? l10n.baota_mysqlInstallRunningHint
                          : installing
                          ? l10n.baota_mysqlInstallProgressHint
                          : !waiting
                          ? l10n.baota_mysqlInstallHint
                          : notQueued
                          ? l10n.baota_mysqlInstallNotQueuedHint
                          : l10n.baota_mysqlInstallCheckingHint,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (task != null) ...[
            const SizedBox(height: 12),
            BaotaMysqlInstallProgressCard(
              task: task!,
              version: taskVersion,
              onRefresh: onRefreshTask,
              onOpenTasks: onOpenTasks,
            ),
          ] else if (installing) ...[
            const SizedBox(height: 12),
            _MysqlPanelInstallProgress(
              startedAt: request?.requestedAt ?? DateTime.now(),
              version: requestedVersion,
              panelMessage: panelMessage,
              log: log,
              onRefresh: onRefreshTask,
            ),
          ] else ...[
            const SizedBox(height: 12),
            _MysqlVersionRow(
              loading: versionsLoading,
              versions: versions,
              selected: selectedVersion,
              error: versionError,
              onRetry: onRetryVersions,
            ),
            if (waiting) ...[
              const SizedBox(height: 10),
              _MysqlNotQueuedNote(
                suggestsDone: notQueued,
                version: requestedVersion,
                panelMessage: panelMessage,
                onRefresh: onRefreshTask,
                onOpenTasks: onOpenTasks,
              ),
            ],
            const SizedBox(height: 10),
            _MysqlInstallButton(
              busy: busy,
              label: _installLabel(
                l10n,
                selectedVersion?.label ?? requestedVersion,
              ),
              onTap: onInstall,
            ),
            if ((lastError ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              _MysqlLastErrorNote(detail: lastError!.trim()),
            ],
          ],
        ],
      ),
    );
  }
}

String _installLabel(AppLocalizations l10n, String version) => version.isEmpty
    ? l10n.baota_mysqlInstall
    : l10n.baota_mysqlInstallVersion(version);

/// 版本选择行：点击后由外层弹出选择面板。
class _MysqlVersionRow extends StatelessWidget {
  const _MysqlVersionRow({
    required this.loading,
    required this.versions,
    required this.selected,
    required this.error,
    required this.onRetry,
  });

  final bool loading;
  final List<BaotaPluginVersion> versions;
  final BaotaPluginVersion? selected;
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.tertiaryBackground(context),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          Icon(
            TablerIcons.versions,
            size: 16,
            color: AppColors.secondaryLabel(context),
          ),
          const SizedBox(width: 8),
          Text(
            l10n.baota_mysqlVersion,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.secondaryLabel(context),
            ),
          ),
          const Spacer(),
          if (loading)
            const CupertinoActivityIndicator(radius: 7)
          else if (error != null)
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              onPressed: onRetry,
              child: Text(
                l10n.baota_mysqlVersionFailed,
                style: TextStyle(
                  fontSize: 13,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              ),
            )
          else
            Text(
              selected == null
                  ? l10n.baota_mysqlVersionDefault
                  : (versions.length > 1
                        ? '${selected!.label}  ›'
                        : selected!.label),
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.label(context),
              ),
            ),
        ],
      ),
    );
  }
}

/// 请求已提交但暂无任务进度：说明状态，并给出刷新与查看任务入口。
class _MysqlNotQueuedNote extends StatelessWidget {
  const _MysqlNotQueuedNote({
    required this.suggestsDone,
    required this.version,
    required this.panelMessage,
    required this.onRefresh,
    required this.onOpenTasks,
  });

  /// 已经过了等待窗口，面板仍没有排队任务。
  final bool suggestsDone;

  /// 本次提交的版本号，用于在等待文字里说明对象。
  final String version;

  /// 面板对安装请求的原始返回消息，为空时不展示。
  final String panelMessage;
  final VoidCallback onRefresh;
  final VoidCallback? onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final statusText = suggestsDone
        ? l10n.baota_mysqlInstallMaybeFinished
        : (version.isEmpty
              ? l10n.baota_mysqlInstalling
              : l10n.baota_mysqlInstallingVersion(version));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!suggestsDone)
          Row(
            children: [
              const CupertinoActivityIndicator(radius: 6),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ),
            ],
          ),
        if (panelMessage.isNotEmpty) ...[
          if (!suggestsDone) const SizedBox(height: 4),
          Text(
            panelMessage,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              height: 1.3,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            if (onOpenTasks != null) ...[
              Expanded(
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  minimumSize: Size.zero,
                  color: AppColors.tertiaryBackground(context),
                  borderRadius: BorderRadius.circular(10),
                  onPressed: onOpenTasks,
                  child: Text(
                    l10n.baota_mysqlViewTasks,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              color: AppColors.tertiaryBackground(context),
              borderRadius: BorderRadius.circular(10),
              onPressed: onRefresh,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    TablerIcons.refresh,
                    size: 14,
                    color: AppColors.label(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    l10n.common_refresh,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MysqlInstallButton extends StatelessWidget {
  const _MysqlInstallButton({
    required this.busy,
    required this.label,
    required this.onTap,
  });

  final bool busy;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton.filled(
      padding: const EdgeInsets.symmetric(vertical: 11),
      minimumSize: Size.zero,
      borderRadius: BorderRadius.circular(12),
      onPressed: busy ? null : onTap,
      child: busy
          ? const CupertinoActivityIndicator(
              radius: 8,
              color: CupertinoColors.white,
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(TablerIcons.download, size: 16),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// 安装任务实时进度：进度条 + 面板日志尾部 + 状态。
///
/// 公开只为便于测试直接渲染安装中的卡片，业务代码统一用
/// [BaotaMysqlServicePanel]。
class BaotaMysqlInstallProgressCard extends StatelessWidget {
  const BaotaMysqlInstallProgressCard({
    super.key,
    required this.task,
    required this.version,
    required this.onRefresh,
    required this.onOpenTasks,
  });

  final BaotaBackgroundTask task;
  final String version;
  final VoidCallback onRefresh;
  final VoidCallback? onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = task.progress;
    final accent = task.isFailed
        ? CupertinoColors.systemRed.resolveFrom(context)
        : CupertinoColors.activeBlue.resolveFrom(context);
    final statusText = task.isDownloading && !task.isWaiting
        ? l10n.baota_mysqlInstallDownloading
        : task.isFinished
        ? l10n.baota_mysqlInstallVerifying
        : task.isWaiting
        ? l10n.baota_mysqlInstallWaiting
        : version.isEmpty
        ? l10n.baota_mysqlInstalling
        : l10n.baota_mysqlInstallingVersion(version);
    final log = task.log.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Container(
            height: 5,
            color: AppColors.tertiaryBackground(context),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              // 面板未返回进度时画一段不确定进度，避免看起来像卡住。
              widthFactor: progress == null
                  ? 0.3
                  : (progress.clamp(0, 100) / 100).toDouble(),
              child: ColoredBox(color: accent),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                statusText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ),
            if (progress != null)
              Text(
                task.progressText.isNotEmpty ? task.progressText : '$progress%',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              )
            else
              Text(
                l10n.baota_mysqlInstallRunningHint,
                style: TextStyle(
                  fontSize: 10.5,
                  color: AppColors.tertiaryLabel(context),
                ),
              ),
          ],
        ),
        if (task.message.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            task.message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.3,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ],
        // 面板任务只给了一句“安装[mysql-5.7]”，日志里最后一个百分比又是
        // 下载速度行里的数字：把任务名、真实的“最后一行输出”和任务 id
        // 摆出来，用户才知道界面到底在跟哪个任务走。
        if (task.name.isNotEmpty || task.id.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            l10n.baota_mysqlInstallTaskMeta(
              (task.name.isEmpty
                  ? (version.isEmpty
                        ? l10n.baota_mysqlInstalling
                        : l10n.baota_mysqlInstallingVersion(version))
                  : task.name),
              _liveOutputOf(log, task.progressText),
              task.id.isEmpty ? '—' : task.id,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.tertiaryLabel(context),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
        if (progress != null) ...[
          const SizedBox(height: 3),
          Text(
            l10n.baota_mysqlInstallPercentIsLogHint,
            style: TextStyle(
              fontSize: 10,
              height: 1.3,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ],
        if (log.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('mysql-install-task-log'),
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 128),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(context),
              borderRadius: BorderRadius.circular(9),
            ),
            child: SingleChildScrollView(
              // 日志越滚越长，默认停在最底部（最新输出），而不是让用户自己
              // 往下翻——面板一直在追加，顶部那几行早就是旧数据了。
              reverse: true,
              child: Text(
                log,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.35,
                  fontFamily: 'monospace',
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ),
          ),
        ],
        if (task.addTime.isNotEmpty || progress != null) ...[
          const SizedBox(height: 3),
          Text(
            [
              if (task.addTime.isNotEmpty) task.addTime,
              // 有进度数字时那一行被百分比占用了，这里补上“可离开此页”。
              if (progress != null) l10n.baota_mysqlInstallRunningHint,
            ].join(' · '),
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            if (onOpenTasks != null) ...[
              Expanded(
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  minimumSize: Size.zero,
                  color: AppColors.tertiaryBackground(context),
                  borderRadius: BorderRadius.circular(10),
                  onPressed: onOpenTasks,
                  child: Text(
                    l10n.baota_mysqlViewTasks,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              color: AppColors.tertiaryBackground(context),
              borderRadius: BorderRadius.circular(10),
              onPressed: onRefresh,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    TablerIcons.refresh,
                    size: 14,
                    color: AppColors.label(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    l10n.common_refresh,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 面板同步安装时没有后台任务，用面板日志与已等待时间展示进度。
class _MysqlPanelInstallProgress extends StatelessWidget {
  const _MysqlPanelInstallProgress({
    required this.startedAt,
    required this.version,
    required this.panelMessage,
    required this.log,
    required this.onRefresh,
  });

  final DateTime startedAt;
  final String version;
  final String panelMessage;
  final String log;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    // 日志尾部可能很长（编译输出），只展示最后几行。
    final lines = log
        .split('\n')
        .map((line) => line.trimRight())
        .where((line) => line.isNotEmpty)
        .toList();
    final tail = lines.length <= 8 ? lines : lines.sublist(lines.length - 8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Container(
            height: 5,
            color: AppColors.tertiaryBackground(context),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: 0.3,
                child: ColoredBox(color: accent),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                version.isEmpty
                    ? l10n.baota_mysqlInstalling
                    : l10n.baota_mysqlInstallingVersion(version),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ),
            Text(
              l10n.baota_mysqlInstallElapsed(_formatElapsed(startedAt)),
              style: TextStyle(
                fontSize: 10.5,
                color: AppColors.secondaryLabel(context),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        if (tail.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 128),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(context),
              borderRadius: BorderRadius.circular(9),
            ),
            child: SingleChildScrollView(
              child: Text(
                tail.join('\n'),
                maxLines: 8,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.35,
                  fontFamily: 'monospace',
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ),
          ),
        ] else if (panelMessage.isNotEmpty) ...[
          // 面板暂无日志时先把面板返回的消息展示出来。
          const SizedBox(height: 8),
          Text(
            panelMessage,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              height: 1.3,
              color: AppColors.tertiaryLabel(context),
            ),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          l10n.baota_mysqlInstallBackgroundHint,
          style: TextStyle(
            fontSize: 10.5,
            height: 1.3,
            color: AppColors.tertiaryLabel(context),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Spacer(),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              color: AppColors.tertiaryBackground(context),
              borderRadius: BorderRadius.circular(10),
              onPressed: onRefresh,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    TablerIcons.refresh,
                    size: 14,
                    color: AppColors.label(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    l10n.common_refresh,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 任务日志里最后一段有意义的输出（多行合并成一行）。
///
/// 优先取带百分比的行，那是面板下载/解压时真正在跳的读数；没有就取最后
/// 一行非空输出。[fallback] 用于日志为空但 DTO 解析出了百分比的情况。
String _liveOutputOf(String log, String fallback) {
  final lines = [
    for (final raw in log.split('\n'))
      if (raw.trim().isNotEmpty) raw.trim(),
  ];
  if (lines.isEmpty) return fallback;
  const maxChars = 48;
  for (var i = lines.length - 1; i >= 0; i--) {
    if (!lines[i].contains('%')) continue;
    return lines[i].length <= maxChars
        ? lines[i]
        : '…${lines[i].substring(lines[i].length - maxChars)}';
  }
  final last = lines.last;
  return last.length <= maxChars ? last : '${last.substring(0, maxChars)}…';
}

String _formatElapsed(DateTime since) {
  final elapsed = DateTime.now().difference(since);
  if (elapsed.inSeconds < 60) return '${elapsed.inSeconds} 秒';
  final minutes = elapsed.inMinutes;
  final seconds = elapsed.inSeconds % 60;
  if (minutes < 60) {
    return seconds == 0 ? '$minutes 分钟' : '$minutes 分 $seconds 秒';
  }
  return '${elapsed.inHours} 小时 ${minutes % 60} 分';
}

/// 上一次安装失败的原因：保留面板日志尾部，方便再次提交前先看清楚。
class _MysqlLastErrorNote extends StatelessWidget {
  const _MysqlLastErrorNote({required this.detail});

  final String detail;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final red = CupertinoColors.systemRed.resolveFrom(context);
    final lines = detail
        .split('\n')
        .map((line) => line.trimRight())
        .where((line) => line.isNotEmpty)
        .toList();
    final tail = lines.length <= 6 ? lines : lines.sublist(lines.length - 6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(TablerIcons.alert_triangle, size: 15, color: red),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                l10n.baota_mysqlInstallFailed,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: red,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 110),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: red.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(9),
          ),
          child: SingleChildScrollView(
            child: Text(
              tail.join('\n'),
              style: TextStyle(
                fontSize: 10.5,
                height: 1.35,
                fontFamily: 'monospace',
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MysqlServiceCard extends StatelessWidget {
  const _MysqlServiceCard({
    required this.running,
    required this.version,
    required this.busyAction,
    required this.onOperate,
  });

  final bool running;
  final String version;
  final String? busyAction;
  final ValueChanged<String> onOperate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = busyAction != null;
    return PanelListCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: CupertinoColors.systemBlue
                      .resolveFrom(context)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  TablerIcons.database,
                  size: 19,
                  color: CupertinoColors.systemBlue.resolveFrom(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'MySQL',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.label(context),
                        ),
                      ),
                    ),
                    // 已安装时在服务卡片上显示面板回报的实际版本号。
                    if (version.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.tertiaryBackground(context),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          version,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              StatusPill(
                label: running
                    ? l10n.baota_statusRunning
                    : l10n.baota_statusStopped,
                active: running,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MysqlActionButton(
                  icon: TablerIcons.player_play,
                  label: l10n.baota_start,
                  color: CupertinoColors.systemGreen,
                  busy: busyAction == 'start',
                  onTap: busy || running ? null : () => onOperate('start'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MysqlActionButton(
                  icon: TablerIcons.player_stop,
                  label: l10n.baota_stop,
                  color: CupertinoColors.systemRed,
                  busy: busyAction == 'stop',
                  onTap: busy || !running ? null : () => onOperate('stop'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MysqlActionButton(
                  icon: TablerIcons.refresh,
                  label: l10n.baota_envRestart,
                  color: CupertinoColors.systemOrange,
                  busy: busyAction == 'restart',
                  onTap: busy ? null : () => onOperate('restart'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MysqlActionButton extends StatelessWidget {
  const _MysqlActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final resolved = CupertinoDynamicColor.resolve(color, context);
    final enabled = onTap != null;
    final effectiveColor = enabled
        ? resolved
        : AppColors.tertiaryLabel(context);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      minimumSize: Size.zero,
      color: effectiveColor.withValues(alpha: enabled ? 0.12 : 0.08),
      borderRadius: BorderRadius.circular(11),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            CupertinoActivityIndicator(radius: 7, color: effectiveColor)
          else
            Icon(icon, size: 15, color: effectiveColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: effectiveColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
