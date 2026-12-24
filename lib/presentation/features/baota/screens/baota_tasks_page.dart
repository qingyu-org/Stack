import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_task_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../widgets/baota_state_views.dart';

/// 活动任务队列的自动刷新间隔。
const _taskPollInterval = Duration(seconds: 3);

/// 面板任务记录同时显示多少条（含历史任务）。
const _taskRecordLimit = 20;

/// 面板后台任务队列：安装、备份、升级等异步任务的进度。
///
/// 面板 v13 的 `/task?action=get_task_lists` 一律返回 `[]`（任务在面板
/// “消息盒子”里看得到，这个接口也读不出来），所以这里改读真正有数据的两处：
/// - `/data?action=getData&table=tasks`：任务记录（排队中 / 执行中 / 已结束，
///   带创建时间与起止时间）；
/// - `/files?action=GetTaskSpeed`：当前执行脚本的实时输出（`msg`），
///   编译安装时这就是唯一能看到进度地方。
class BaotaTasksPage extends ConsumerStatefulWidget {
  const BaotaTasksPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaTasksPage> createState() => _BaotaTasksPageState();
}

/// 任务记录与实时输出的组合。
class _TasksSnapshot {
  const _TasksSnapshot({required this.tasks, this.live});

  final List<BaotaBackgroundTask> tasks;
  final BaotaTaskProgress? live;

  /// 执行中的任务（任务表里 `-1`），没有就返回 `null`。
  BaotaBackgroundTask? get running {
    for (final task in tasks) {
      if (task.isRunning) return task;
    }
    return null;
  }

  bool get isEmpty => tasks.isEmpty && live == null;
}

class _BaotaTasksPageState extends ConsumerState<BaotaTasksPage> {
  _TasksSnapshot? _snapshot;
  Object? _error;
  bool _loading = true;
  bool _polling = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _pollTimer = Timer.periodic(
      _taskPollInterval,
      (_) => unawaited(_load(silent: true)),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (_polling) return;
    _polling = true;
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final api = BaotaTaskApi(client);
      final tasks = await api.listTaskRecords(limit: _taskRecordLimit);
      // 实时输出单独读：没有任务在执行时面板会返回“当前没有任务队列在执行”，
      // 这不算失败，列表照常展示。
      BaotaTaskProgress? live;
      try {
        live = await api.getTaskSpeed();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _snapshot = _TasksSnapshot(tasks: tasks, live: live);
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        // 静默刷新失败时保留上一次结果，避免页面闪成错误页。
        if (!silent || _snapshot == null) _error = error;
        _loading = false;
      });
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final snapshot = _snapshot;
    final Widget body;
    if (_error != null && snapshot == null) {
      body = BaotaErrorView(error: _error!, onRetry: _load);
    } else if (_loading && snapshot == null) {
      body = const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: PanelListSkeleton(itemCount: 5, itemHeight: 76),
      );
    } else if (snapshot == null || snapshot.isEmpty) {
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
        children: [
          AppEmptyState(
            icon: TablerIcons.list_check,
            title: l10n.baota_tasksEmpty,
            actionLabel: l10n.common_refresh,
            onAction: _load,
          ),
        ],
      );
    } else {
      body = _TaskList(snapshot: snapshot, onRefresh: _load);
    }
    return FrostedScaffold(
      title: l10n.baota_tasksTitle,
      trailingBuilder: (isDark, isOverlapping) => CupertinoButton(
        padding: const EdgeInsets.all(6),
        minimumSize: Size.zero,
        onPressed: _load,
        child: Icon(
          TablerIcons.refresh,
          size: 20,
          color: AppColors.label(context),
        ),
      ),
      body: body,
    );
  }
}

class _TaskList extends StatelessWidget {
  const _TaskList({required this.snapshot, required this.onRefresh});

  final _TasksSnapshot snapshot;
  final Future<void> Function({bool silent}) onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final running = snapshot.running;
    final live = snapshot.live;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        FrostedScaffold.contentTopPadding(context) + 6,
        16,
        32,
      ),
      children: [
        // 实时输出放最上面：编译安装时任务表只告诉你“在执行”，
        // 真正在做什么、装到哪一步只能从这里看。
        if (live != null) ...[
          _LiveOutputCard(
            progress: live,
            task: running,
            onRefresh: () => onRefresh(),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          l10n.baota_tasksRecordTitle,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(height: 8),
        for (final task in snapshot.tasks) ...[
          _TaskCard(
            task: task,
            liveLog:
                live != null &&
                    (live.taskId.isNotEmpty
                        ? live.taskId == task.id
                        : task.isRunning)
                ? live.log
                : '',
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

Widget _statusPill(BuildContext context, BaotaBackgroundTask task) {
  final l10n = context.l10n;
  final String label;
  if (task.isFailed) {
    label = l10n.baota_pluginInstallFailed;
  } else if (task.isRunning) {
    label = l10n.log_executing;
  } else if (task.isWaiting) {
    label = l10n.baota_mysqlInstallWaiting;
  } else if (task.isFinished) {
    label = l10n.common_done;
  } else {
    label = task.status.isEmpty ? l10n.common_unknown : task.status;
  }
  return StatusPill(label: label, active: task.isRunning ? true : null);
}

/// 任务输出里最后一段有内容的文本，用于卡片上的一行摘要。
String _lastLine(String text) {
  final lines = [
    for (final raw in text.split('\n'))
      if (raw.trim().isNotEmpty) raw.trim(),
  ];
  if (lines.isEmpty) return '';
  final last = lines.last;
  return last.length <= 120 ? last : '${last.substring(0, 120)}…';
}

Widget _logBox(BuildContext context, String log, {Key? key}) {
  return Container(
    key: key,
    width: double.infinity,
    constraints: const BoxConstraints(maxHeight: 160),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.tertiaryBackground(context),
      borderRadius: BorderRadius.circular(9),
    ),
    child: SingleChildScrollView(
      // 面板一直在追加输出，默认停在最底部的最新行。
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
  );
}

/// 当前执行脚本的实时输出（`GetTaskSpeed`）。
class _LiveOutputCard extends StatelessWidget {
  const _LiveOutputCard({
    required this.progress,
    required this.task,
    required this.onRefresh,
  });

  final BaotaTaskProgress progress;
  final BaotaBackgroundTask? task;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accent = CupertinoColors.systemBlue.resolveFrom(context);
    final name = task?.name.isNotEmpty == true
        ? task!.name
        : (progress.name.isEmpty ? l10n.baota_tasksLiveTitle : progress.name);
    final log = progress.log.isNotEmpty
        ? progress.log
        : (progress.execString.isNotEmpty
              ? progress.execString
              : progress.summary);
    final elapsed = task?.elapsedTextOrEmpty ?? '';
    return PanelListCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(TablerIcons.terminal_2, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (task != null) _statusPill(context, task!),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (progress.taskId.isNotEmpty)
                l10n.baota_tasksTaskId(progress.taskId),
              if (elapsed.isNotEmpty) l10n.baota_tasksElapsed(elapsed),
              if (progress.isDownloading) l10n.baota_tasksDownloading,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.tertiaryLabel(context),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          _logBox(context, log, key: const ValueKey('task-live-log')),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: CupertinoButton(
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
          ),
        ],
      ),
    );
  }
}

/// 一条任务记录（`/data?action=getData&table=tasks`）。
class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, this.liveLog = ''});

  final BaotaBackgroundTask task;

  /// 执行中的任务对应的实时输出；历史任务为空。
  final String liveLog;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final log = liveLog.trim().isNotEmpty
        ? liveLog.trim()
        : (task.log.trim().isNotEmpty ? task.log.trim() : task.message.trim());
    final summary = _lastLine(log);
    final elapsed = task.elapsedTextOrEmpty;
    final times = [
      if (task.addTime.isNotEmpty) l10n.baota_tasksCreatedAt(task.addTime),
      if (elapsed.isNotEmpty)
        task.isRunning
            ? l10n.baota_tasksElapsed(elapsed)
            : l10n.baota_tasksTook(elapsed),
    ].join(' · ');
    return PanelListCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                TablerIcons.list_check,
                size: 18,
                color: task.isFailed
                    ? CupertinoColors.systemRed.resolveFrom(context)
                    : CupertinoColors.systemTeal.resolveFrom(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  task.name.isEmpty
                      ? l10n.baota_tasksTaskId(task.id)
                      : task.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _statusPill(context, task),
            ],
          ),
          if (task.id.isNotEmpty || times.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (task.id.isNotEmpty) l10n.baota_tasksTaskId(task.id),
                if (times.isNotEmpty) times,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: AppColors.tertiaryLabel(context),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          if (summary.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                fontFamily: 'monospace',
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
