import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_plugin_api.dart';
import '../../../../data/api/baota/baota_task_api.dart';
import '../../../../data/dto/baota/baota_plugin_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/app_action_picker_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_action_button.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/app_picker.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../plugins/baota_plugin_specs.dart';
import '../widgets/baota_plugin_widgets.dart';
import '../providers/baota_plugin_provider.dart';
import '../providers/baota_providers.dart';
import 'baota_fail2ban_plugin_page.dart';
import 'baota_syssafe_plugin_page.dart';
import 'baota_tasks_page.dart';
import 'baota_total_modern_page.dart';
import 'baota_waf_page.dart';

/// 插件安装任务自动刷新的间隔。
const _pluginInstallPollInterval = Duration(seconds: 2);

/// 面板接受安装请求后，等多久仍看不到任务才判定“没有排队”。
const _pluginQueuedGrace = Duration(seconds: 20);

/// 面板退出登录 / 掉线时的业务错误提示。
const _sessionExpiredMarkers = ['REQUEST_TOKEN_ERROR', '请先登录'];

bool _looksLikeSessionExpired(String message) =>
    _sessionExpiredMarkers.any(message.contains);

enum _PluginInstallPhase {
  preparing,
  installingScript,
  queued,
  running,
  verifying,
  succeeded,
  failed,
}

class _PluginInstallSession {
  _PluginInstallSession({
    required this.spec,
    required this.pluginName,
    required this.matchNames,
    required this.version,
    required this.baselineTaskId,
  }) : startedAt = DateTime.now();

  final BaotaPluginSpec spec;
  final String pluginName;
  final Set<String> matchNames;
  String version;
  final int baselineTaskId;
  final DateTime startedAt;
  _PluginInstallPhase phase = _PluginInstallPhase.preparing;
  String taskId = '';
  String log = '';
  String panelMessage = '';
  String error = '';
  double? downloadPercent;
  int finishChecks = 0;
  bool speedPolling = false;
  bool logPolling = false;

  bool get isAsyncPhase =>
      phase == _PluginInstallPhase.queued ||
      phase == _PluginInstallPhase.running ||
      phase == _PluginInstallPhase.verifying;

  bool get isPending =>
      phase == _PluginInstallPhase.preparing ||
      phase == _PluginInstallPhase.installingScript ||
      isAsyncPhase;
}

/// 宝塔插件中心：已适配插件的状态探测、安装/卸载入口与管理页面。
class BaotaPluginCenterPage extends ConsumerStatefulWidget {
  const BaotaPluginCenterPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaPluginCenterPage> createState() =>
      _BaotaPluginCenterPageState();
}

class _BaotaPluginCenterPageState extends ConsumerState<BaotaPluginCenterPage> {
  String? _busyPlugin;
  String? _busyOp;

  /// 每个插件当前选中的可安装版本（默认面板给的第一个）。
  final Map<String, BaotaPluginVersion> _selectedVersions = {};

  /// 本次页面会话内的插件安装状态。
  final Map<String, _PluginInstallSession> _sessions = {};

  /// 已提示过结束结果的安装任务 id，避免轮询重复弹提示。
  final Set<String> _notifiedInstalls = {};
  final Set<Timer> _timers = {};
  Timer? _pollTimer;
  bool _polling = false;

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    super.dispose();
  }

  void _syncPollTimer(bool shouldPoll) {
    if (!mounted) return;
    if (shouldPoll && _pollTimer == null) {
      _pollTimer = Timer.periodic(
        _pluginInstallPollInterval,
        (_) => _pollInstalls(),
      );
    } else if (!shouldPoll && _pollTimer != null) {
      _pollTimer!.cancel();
      _pollTimer = null;
    }
  }

  Future<void> _install(BaotaPluginSpec spec, BaotaPluginInfo info) async {
    if (_busyPlugin != null) return;
    final l10n = context.l10n;
    final title = _titleFor(context, spec);
    // 先收集插件内部名：面板任务名里通常带它，用来匹配后台任务。
    final names = {
      if (info.name.isNotEmpty) info.name.toLowerCase(),
      for (final name in spec.candidates) name.toLowerCase(),
    };
    final version = await _pickVersion(spec, info, title);
    if (version == null || !mounted) return;

    final confirmed = await showAppConfirmSheet(
      context,
      title: '$title · ${l10n.baota_pluginInstall}',
      content: version.version.isEmpty
          ? l10n.baota_pluginInstallConfirmContent
          : l10n.baota_pluginInstallConfirmVersion(version.version),
      icon: spec.icon,
      confirmText: l10n.baota_pluginInstall,
    );
    if (!confirmed || !mounted) return;

    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    if (!mounted) return;
    final api = BaotaPluginApi(client);
    final existingTasks =
        ref.read(baotaBackgroundTasksProvider(widget.serverId)).valueOrNull ??
        const <BaotaBackgroundTask>[];
    final baselineTaskId = _maxTaskId(existingTasks);
    final session = _PluginInstallSession(
      spec: spec,
      pluginName: info.name,
      matchNames: names,
      version: version.version.isEmpty
          ? info.availableVersion
          : version.version,
      baselineTaskId: baselineTaskId,
    );
    setState(() {
      _sessions[spec.id] = session;
      _busyPlugin = spec.id;
      _busyOp = 'install';
    });
    ref.invalidate(baotaBackgroundTasksProvider(widget.serverId));
    final downloadTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _pollDownloadSpeed(session, api),
    );
    _timers.add(downloadTimer);
    try {
      final result = await api.install(
        info.name,
        version: version.version,
        minVersion: version.minVersion,
      );
      downloadTimer.cancel();
      _timers.remove(downloadTimer);
      if (!mounted) {
        // 页面已经销毁时仍要把两步安装的第二步执行完，避免插件包只下载
        // 解压却没有执行 install.sh。
        if (result.needsInputPackage) {
          try {
            await api.inputPackage(
              pluginName: result.pluginName.isEmpty
                  ? info.name
                  : result.pluginName,
              tmpPath: result.tmpPath,
              installOpt: result.installOpt,
            );
          } catch (_) {}
        }
        return;
      }
      if (!result.started) {
        setState(() {
          _sessions.remove(spec.id);
          _busyPlugin = null;
          _busyOp = null;
        });
        showAppSuccessToast(l10n.baota_pluginAlreadyInstalled(title));
        return;
      }
      if (result.version.isNotEmpty) session.version = result.version;
      session.panelMessage = result.message?.trim() ?? '';
      if (result.needsInputPackage) {
        await _runInputPackage(
          spec: spec,
          session: session,
          api: api,
          pluginName: result.pluginName.isEmpty ? info.name : result.pluginName,
          tmpPath: result.tmpPath,
          installOpt: result.installOpt,
        );
        return;
      }
      if (result.completed) {
        session.phase = _PluginInstallPhase.succeeded;
        setState(() {
          _busyPlugin = null;
          _busyOp = null;
        });
        _refresh();
        showAppSuccessToast(l10n.baota_pluginInstallSucceeded(title));
      } else {
        session.phase = _PluginInstallPhase.queued;
        setState(() {
          _busyPlugin = null;
          _busyOp = null;
        });
        ref.invalidate(baotaBackgroundTasksProvider(widget.serverId));
        _refresh();
        showAppSuccessToast(
          l10n.baota_pluginInstalledToast,
          description: session.version.isEmpty
              ? l10n.baota_pluginInstallQueued
              : l10n.baota_pluginInstallQueuedVersion(session.version),
        );
      }
    } catch (error) {
      downloadTimer.cancel();
      _timers.remove(downloadTimer);
      if (!mounted) return;
      final detail = baotaCleanInstallMessage(error);
      setState(() {
        session.phase = _PluginInstallPhase.failed;
        session.error = detail;
        _busyPlugin = null;
        _busyOp = null;
      });
      showAppErrorToast(
        l10n.baota_pluginInstallFailed,
        description: detail.isEmpty ? null : detail,
      );
    }
  }

  Future<void> _runInputPackage({
    required BaotaPluginSpec spec,
    required _PluginInstallSession session,
    required BaotaPluginApi api,
    required String pluginName,
    required String tmpPath,
    required String installOpt,
  }) async {
    if (mounted) {
      setState(() {
        session.phase = _PluginInstallPhase.installingScript;
        session.downloadPercent = null;
      });
    }
    final logTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _pollPackageLog(session),
    );
    _timers.add(logTimer);
    try {
      final message = await api.inputPackage(
        pluginName: pluginName,
        tmpPath: tmpPath,
        installOpt: installOpt,
      );
      logTimer.cancel();
      _timers.remove(logTimer);
      if (!mounted) return;
      final l10n = context.l10n;
      setState(() {
        session.phase = _PluginInstallPhase.succeeded;
        if (message.trim().isNotEmpty) {
          session.panelMessage = message.trim();
        }
      });
      _refresh();
      showAppSuccessToast(
        l10n.baota_pluginInstallSucceeded(_titleFor(context, spec)),
      );
    } catch (error) {
      logTimer.cancel();
      _timers.remove(logTimer);
      if (!mounted) return;
      final l10n = context.l10n;
      final detail = baotaCleanInstallMessage(error);
      setState(() {
        session.phase = _PluginInstallPhase.failed;
        session.error = detail;
      });
      showAppErrorToast(
        l10n.baota_pluginInstallFailedOf(_titleFor(context, spec)),
        description: detail.isEmpty ? null : detail,
      );
    } finally {
      if (mounted) {
        setState(() {
          if (_busyPlugin == spec.id) {
            _busyPlugin = null;
            _busyOp = null;
          }
        });
      }
    }
  }

  Future<void> _pollDownloadSpeed(
    _PluginInstallSession session,
    BaotaPluginApi api,
  ) async {
    if (session.speedPolling ||
        session.phase != _PluginInstallPhase.preparing) {
      return;
    }
    session.speedPolling = true;
    try {
      final speed = await api.downloadSpeed(session.pluginName);
      if (!mounted ||
          speed == null ||
          session.phase != _PluginInstallPhase.preparing) {
        return;
      }
      setState(() => session.downloadPercent = speed.percent);
    } catch (_) {
      // 下载进度只是辅助信息，面板未提供进度时忽略。
    } finally {
      session.speedPolling = false;
    }
  }

  Future<void> _pollPackageLog(_PluginInstallSession session) async {
    if (session.logPolling || !mounted) return;
    session.logPolling = true;
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final log = await BaotaTaskApi(client).getExecShellMsg();
      if (!mounted || log == null || log.trim().isEmpty) return;
      setState(() => session.log = log.trim());
    } catch (_) {
      // 插件安装日志文件会被面板清理，读不到时保持已有日志。
    } finally {
      session.logPolling = false;
    }
  }

  int _maxTaskId(List<BaotaBackgroundTask> tasks) {
    var max = 0;
    for (final task in tasks) {
      final id = int.tryParse(task.id);
      if (id != null && id > max) max = id;
    }
    return max;
  }

  /// 选择安装版本；面板只给一个版本或读不到版本列表时直接返回该版本。
  Future<BaotaPluginVersion?> _pickVersion(
    BaotaPluginSpec spec,
    BaotaPluginInfo info,
    String title,
  ) async {
    final versions = info.selectableVersions;
    if (versions.isEmpty) {
      return BaotaPluginVersion(
        version: info.availableVersion,
        minVersion: info.availableMinVersion,
      );
    }
    if (versions.length == 1) return versions.first;
    // 面板已经排除了不兼容的版本，选择列表里只放能装的。
    final supported = info.supportedVersions;
    final options = supported.isEmpty ? versions : supported;
    final l10n = context.l10n;
    final current = _selectedVersions[spec.id] ?? options.first;
    final picked = await showAppActionPickerSheet<BaotaPluginVersion>(
      context,
      title: '$title · ${l10n.baota_pluginVersion}',
      options: [
        for (final version in options)
          AppPickerOption(
            value: version,
            label: version.label,
            icon: spec.icon,
          ),
      ],
      selectedValue: current,
    );
    if (picked != null) _selectedVersions[spec.id] = picked;
    return picked;
  }

  Future<void> _uninstall(BaotaPluginSpec spec, BaotaPluginInfo info) async {
    final l10n = context.l10n;
    if (_busyPlugin != null) return;
    final confirmed = await showAppConfirmSheet(
      context,
      title: '${_titleFor(context, spec)} · ${l10n.baota_pluginUninstall}',
      content: l10n.baota_pluginUninstallConfirmContent,
      icon: TablerIcons.trash,
      confirmText: l10n.baota_pluginUninstall,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _busyPlugin = spec.id;
      _busyOp = 'uninstall';
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await BaotaPluginApi(client).uninstall(info.name);
      if (!mounted) return;
      _sessions.remove(spec.id);
      showAppSuccessToast(l10n.baota_pluginUninstalledToast);
      _refresh();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(
        l10n.baota_pluginUninstallFailed,
        description: '$error',
      );
    } finally {
      if (mounted) {
        setState(() {
          _busyPlugin = null;
          _busyOp = null;
        });
      }
    }
  }

  void _refresh() {
    ref.invalidate(baotaPluginCatalogProvider(widget.serverId));
    ref.invalidate(baotaWafProvider(widget.serverId));
    ref.invalidate(baotaWafAvailableProvider(widget.serverId));
  }

  /// 轮询一次：刷新任务队列、安装日志，并在任务结束后核对插件状态。
  Future<void> _pollInstalls() async {
    if (_polling || !mounted) return;
    _polling = true;
    try {
      ref.invalidate(baotaBackgroundTasksProvider(widget.serverId));
      List<BaotaBackgroundTask> tasks = const [];
      try {
        tasks = await ref.read(
          baotaBackgroundTasksProvider(widget.serverId).future,
        );
      } catch (_) {}
      if (!mounted) return;
      final pending = _sessions.values
          .where((session) => session.isAsyncPhase)
          .toList();
      if (pending.isEmpty) return;
      var finishedAny = false;
      for (final session in pending) {
        if (!mounted) return;
        final client = await ref.read(
          baotaClientProvider(widget.serverId).future,
        );
        final api = BaotaPluginApi(client);
        final task = _matchActiveTaskForSession(session, tasks);
        if (task != null) {
          if (task.id.isNotEmpty) session.taskId = task.id;
          if (task.log.isNotEmpty) session.log = task.log;
          if (task.isFailed) {
            session.phase = _PluginInstallPhase.failed;
            session.error = task.message.isNotEmpty ? task.message : task.log;
            _notifyPluginFailure(session);
            continue;
          }
          if (task.isFinished) {
            session.phase = _PluginInstallPhase.verifying;
          } else if (task.isRunning) {
            session.phase = _PluginInstallPhase.running;
          } else if (task.isWaiting) {
            session.phase = _PluginInstallPhase.queued;
          }
        } else if (session.taskId.isNotEmpty) {
          session.phase = _PluginInstallPhase.verifying;
          try {
            final finished = await BaotaTaskApi(
              client,
            ).findTask(session.taskId);
            if (finished != null) {
              if (finished.log.isNotEmpty) session.log = finished.log;
              if (finished.isFailed) {
                session.phase = _PluginInstallPhase.failed;
                session.error = finished.message.isNotEmpty
                    ? finished.message
                    : session.log;
                _notifyPluginFailure(session);
                continue;
              }
            }
          } catch (_) {}
        }
        if (!mounted) return;
        // 任务 `status=1` 只代表安装脚本执行结束，要以 `setup=true` 为准。
        BaotaPluginInfo? info;
        try {
          info = await api.find(session.pluginName);
        } catch (error) {
          // 面板掉登录时无论装没装好都查不到状态，别再按“失败”反复轮询。
          if (error is BaotaPluginException &&
              _looksLikeSessionExpired(error.message)) {
            session.phase = _PluginInstallPhase.failed;
            session.error = error.message;
            _notifyPluginFailure(session);
            continue;
          }
        }
        if (!mounted) return;
        if (info?.installed == true) {
          session.phase = _PluginInstallPhase.succeeded;
          finishedAny = true;
          if (_notifiedInstalls.add(
            'ok-${session.spec.id}-${session.startedAt.microsecondsSinceEpoch}',
          )) {
            showAppSuccessToast(
              context.l10n.baota_pluginInstallSucceeded(
                _titleFor(context, session.spec),
              ),
            );
          }
          continue;
        }
        if (session.phase == _PluginInstallPhase.verifying) {
          session.finishChecks++;
          if (session.finishChecks >= 3) {
            session.phase = _PluginInstallPhase.failed;
            session.error = session.log.isNotEmpty
                ? session.log
                : session.panelMessage;
            _notifyPluginFailure(session);
          }
        } else if (session.taskId.isEmpty &&
            DateTime.now().difference(session.startedAt) > _pluginQueuedGrace) {
          session.phase = _PluginInstallPhase.failed;
          session.error = session.panelMessage;
          _notifyPluginFailure(session);
        }
      }
      if (!mounted) return;
      setState(() {});
      if (finishedAny) _refresh();
      // 有会话已经结束（成功或失败）就停掉轮询，避免卡在错误状态里
      // 每 2 秒刷一次任务队列。
      if (!_sessions.values.any((session) => session.isPending)) {
        _syncPollTimer(false);
      }
    } finally {
      _polling = false;
    }
  }

  void _notifyPluginFailure(_PluginInstallSession session) {
    if (!mounted) return;
    if (!_notifiedInstalls.add(
      'fail-${session.spec.id}-${session.taskId}-'
      '${session.startedAt.microsecondsSinceEpoch}',
    )) {
      return;
    }
    final detail = session.error.trim();
    showAppErrorToast(
      context.l10n.baota_pluginInstallFailedOf(
        _titleFor(context, session.spec),
      ),
      description: detail.isEmpty ? null : detail,
    );
  }

  BaotaBackgroundTask? _matchActiveTaskForSession(
    _PluginInstallSession session,
    List<BaotaBackgroundTask> tasks,
  ) {
    final title = _titleFor(context, session.spec).toLowerCase();
    for (final task in tasks) {
      if (!task.isActive && !task.isFailed) continue;
      if (session.taskId.isNotEmpty && task.id == session.taskId) return task;
      final haystack = task.searchableText;
      final installLike =
          haystack.contains('install') || haystack.contains('安装');
      if (!installLike) continue;
      final numericId = int.tryParse(task.id);
      if (session.baselineTaskId > 0 &&
          numericId != null &&
          numericId <= session.baselineTaskId) {
        continue;
      }
      if (session.matchNames.any(haystack.contains)) return task;
      if (title.isNotEmpty && haystack.contains(title)) return task;
    }
    return null;
  }

  /// 在活动任务队列里找某个插件的安装任务（页面被动展示或本次会话匹配）。
  BaotaBackgroundTask? _matchActiveTaskForEntry(
    BaotaPluginCatalogEntry entry,
    List<BaotaBackgroundTask>? tasks,
    _PluginInstallSession? session,
  ) {
    if (tasks == null) return null;
    if (session != null && session.taskId.isNotEmpty) {
      for (final task in tasks) {
        if (task.id == session.taskId) return task;
      }
    }
    final title = _titleFor(context, entry.spec).toLowerCase();
    final names = {
      if (entry.info?.name.isNotEmpty == true) entry.info!.name.toLowerCase(),
      if (session != null) ...session.matchNames,
      for (final name in entry.spec.candidates) name.toLowerCase(),
    };
    for (final task in tasks) {
      if (!task.isActive && !task.isFailed) continue;
      final haystack = task.searchableText;
      final installLike =
          haystack.contains('install') || haystack.contains('安装');
      if (!installLike) continue;
      if (names.any(haystack.contains)) return task;
      if (title.isNotEmpty && haystack.contains(title)) return task;
    }
    return null;
  }

  void _open(BaotaPluginCatalogEntry entry, BaotaPluginInfo info) {
    final Widget? page = switch (entry.spec.id) {
      'monitor' => BaotaTotalModernPage(
        serverId: widget.serverId,
        pluginName: info.name,
        version: info.installedVersion,
      ),
      'btwaf' => BaotaWafPage(serverId: widget.serverId),
      'syssafe' => BaotaSysSafePluginPage(serverId: widget.serverId),
      'fail2ban' => BaotaFail2banPluginPage(serverId: widget.serverId),
      _ => null,
    };
    if (page == null) return;
    Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaPluginCatalogProvider(widget.serverId));
    final tasks = ref
        .watch(baotaBackgroundTasksProvider(widget.serverId))
        .valueOrNull;
    final hasPendingSession = _sessions.values.any(
      (session) => session.isAsyncPhase,
    );
    final hasActiveInstallTask = (tasks ?? const <BaotaBackgroundTask>[]).any(
      (task) =>
          task.isActive &&
          (task.searchableText.contains('install') ||
              task.searchableText.contains('安装')),
    );
    // 有安装任务在跑时每 2 秒刷新队列、进度与日志。
    final shouldPoll = hasPendingSession || hasActiveInstallTask;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _syncPollTimer(shouldPoll),
    );
    return FrostedScaffold(
      title: l10n.baota_pluginCenterTitle,
      trailingBuilder: (isDark, isOverlapping) => Semantics(
        button: true,
        label: l10n.common_refresh,
        child: FrostedActionButton(
          text: '',
          icon: TablerIcons.refresh,
          isDark: isDark,
          isOverlapping: isOverlapping,
          onTap: _refresh,
        ),
      ),
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: FrostedScaffold.contentTopPadding(context) + 8,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            sliver: async.when(
              loading: () => const PanelListSkeletonSliver(
                itemCount: 6,
                itemHeight: 88,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: AppEmptyState(
                    icon: TablerIcons.package_off,
                    title: l10n.baota_pluginCheckFailed,
                    subtitle: '$error',
                    actionLabel: l10n.common_retry,
                    onAction: _refresh,
                  ),
                ),
              ),
              data: (catalog) {
                // 目录已确认安装成功后，清掉临时的“成功”会话，让卡片
                // 回落到目录里的真实状态。
                final cleanup = _sessions.values
                    .where(
                      (session) =>
                          session.phase == _PluginInstallPhase.succeeded &&
                          catalog.entries.any(
                            (entry) =>
                                entry.spec.id == session.spec.id &&
                                entry.info?.installed == true,
                          ),
                    )
                    .map((session) => session.spec.id)
                    .toList();
                if (cleanup.isNotEmpty) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    setState(() {
                      for (final id in cleanup) {
                        _sessions.remove(id);
                      }
                    });
                  });
                }
                var installed = 0;
                var available = 0;
                for (final entry in catalog.entries) {
                  final info = entry.info;
                  final session = _sessions[entry.spec.id];
                  final ok =
                      info?.installed == true ||
                      session?.phase == _PluginInstallPhase.succeeded;
                  if (ok) {
                    installed++;
                  } else if (info?.canInstall == true) {
                    available++;
                  }
                }
                return SliverList.list(
                  children: [
                    _CatalogHeader(
                      installed: installed,
                      available: available,
                      total: catalog.entries.length,
                    ),
                    const SizedBox(height: 14),
                    _SectionHeader(
                      title: l10n.baota_pluginCenterTitle,
                      trailing: '${catalog.entries.length}',
                    ),
                    for (final entry in catalog.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _buildPluginCard(entry, tasks),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPluginCard(
    BaotaPluginCatalogEntry entry,
    List<BaotaBackgroundTask>? tasks,
  ) {
    final session = _sessions[entry.spec.id];
    final installTask = _matchActiveTaskForEntry(entry, tasks, session);
    final canInstall =
        entry.info != null &&
        entry.info!.canInstall &&
        (installTask == null || installTask.isFailed) &&
        (session == null || session.phase == _PluginInstallPhase.failed);
    final busy = _busyPlugin == entry.spec.id;
    return _PluginCard(
      entry: entry,
      installTask: installTask,
      installSession: session,
      busy: busy,
      busyLabel: busy ? _busyOp : null,
      title: _titleFor(context, entry.spec),
      subtitle: _subtitleFor(context, entry.spec),
      onInstall: canInstall ? () => _install(entry.spec, entry.info!) : null,
      onUninstall:
          entry.info?.installed == true && !(session?.isPending ?? false)
          ? () => _uninstall(entry.spec, entry.info!)
          : null,
      actionsEnabled: _busyPlugin == null,
      onOpen: entry.info?.installed == true
          ? () => _open(entry, entry.info!)
          : null,
      onRetry: entry.error != null
          ? () => ref.invalidate(baotaPluginCatalogProvider(widget.serverId))
          : null,
      onOpenTasks: () => Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => BaotaTasksPage(serverId: widget.serverId),
        ),
      ),
    );
  }

  /// 每个插件 id 对应自己的名字，不能共用“网站监控”这一条文案。
  String _titleFor(BuildContext context, BaotaPluginSpec spec) {
    final l10n = context.l10n;
    return switch (spec.id) {
      'monitor' => l10n.baota_pluginSiteMonitor,
      'btwaf' => l10n.baota_wafTitle,
      'syssafe' => l10n.baota_pluginSyssafe,
      'fail2ban' => l10n.baota_pluginFail2banTitle,
      _ => spec.id,
    };
  }

  String _subtitleFor(BuildContext context, BaotaPluginSpec spec) {
    final l10n = context.l10n;
    return switch (spec.id) {
      'monitor' => l10n.baota_pluginSiteMonitorSubtitle,
      'btwaf' => l10n.baota_wafSubtitle,
      'syssafe' => l10n.baota_pluginSyssafeSubtitle,
      'fail2ban' => l10n.baota_pluginFail2banSubtitle,
      _ => '',
    };
  }
}

/// 顶部概览：已安装比例 + 一行关键数字。
class _CatalogHeader extends StatelessWidget {
  const _CatalogHeader({
    required this.installed,
    required this.available,
    required this.total,
  });

  final int installed;
  final int available;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = total == 0 ? 0.0 : installed / total;
    final indigo = CupertinoColors.systemIndigo.resolveFrom(context);
    final teal = BaotaPluginPalette.acceptor(context);
    final missing = total - installed;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      backgroundAlpha: 0.72,
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [indigo, teal],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: indigo.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const ColorFiltered(
                  colorFilter: ColorFilter.mode(
                    CupertinoColors.white,
                    BlendMode.srcIn,
                  ),
                  child: Icon(TablerIcons.plug_connected, size: 22),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.baota_pluginCenterTitle,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.label(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.baota_pluginCenterSubtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$installed',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.label(context),
                            height: 1.05,
                          ),
                        ),
                        TextSpan(
                          text: ' / $total',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.tertiaryLabel(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.baota_pluginInstalled,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              children: [
                Container(
                  height: 6,
                  color: AppColors.tertiaryBackground(context),
                ),
                FractionallySizedBox(
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [indigo, teal]),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _HeaderStat(
                label: l10n.baota_pluginInstalled,
                value: '$installed',
                color: teal,
              ),
              const _HeaderDivider(),
              _HeaderStat(
                label: l10n.baota_pluginInstall,
                value: '$available',
                color: indigo,
              ),
              const _HeaderDivider(),
              _HeaderStat(
                label: l10n.baota_pluginNotInstalled,
                value: '$missing',
                color: AppColors.tertiaryLabel(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.label(context),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderDivider extends StatelessWidget {
  const _HeaderDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 0.5,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      color: AppColors.separator(context).withValues(alpha: 0.2),
    );
  }
}

/// 列表分区标题：左侧短竖条 + 标题，右侧可选计数。
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 4, 9),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 13,
            decoration: BoxDecoration(
              color: BaotaPluginPalette.acceptor(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.label(context),
              letterSpacing: 0.2,
            ),
          ),
          const Spacer(),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
        ],
      ),
    );
  }
}

class _PluginCard extends StatelessWidget {
  const _PluginCard({
    required this.entry,
    required this.installTask,
    required this.installSession,
    required this.busy,
    required this.busyLabel,
    required this.title,
    required this.subtitle,
    required this.onInstall,
    required this.onUninstall,
    required this.actionsEnabled,
    required this.onOpen,
    required this.onRetry,
    required this.onOpenTasks,
  });

  final BaotaPluginCatalogEntry entry;

  /// 面板活动队列里匹配到的安装任务（用于展示进度与日志）。
  final BaotaBackgroundTask? installTask;

  /// 本次页面内发起的安装会话（下载进度、脚本日志、失败原因等）。
  final _PluginInstallSession? installSession;

  /// 安装/卸载请求进行中的插件；此时按钮显示转圈。
  final bool busy;
  final String? busyLabel;
  final String title;
  final String subtitle;
  final VoidCallback? onInstall;
  final VoidCallback? onUninstall;
  final bool actionsEnabled;
  final VoidCallback? onOpen;
  final VoidCallback? onRetry;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spec = entry.spec;
    final info = entry.info;
    final installed = info?.installed ?? false;
    final accent = Color(spec.accent);
    final task = installTask;
    final session = installSession;
    final sessionPending = session != null && session.isPending;
    final sessionFailed = session?.phase == _PluginInstallPhase.failed;
    final sessionSucceeded = session?.phase == _PluginInstallPhase.succeeded;
    final activeTask = task != null && task.isActive ? task : null;
    final installing = sessionPending || activeTask != null;
    final failed = sessionFailed || (task != null && task.isFailed);
    // 面板在安装脚本跑完前仍报“未安装”，此时以任务状态为准。
    final effectivelyInstalled = installed || sessionSucceeded;
    final version = installed
        ? (info?.installedVersion ?? '')
        : session != null && session.version.isNotEmpty
        ? session.version
        : (info?.availableVersion ?? '');
    final canOpen = installed && onOpen != null;
    // 面板明确拒绝过的版本不提供安装按钮：点了只会再弹一次同样的提示。
    final incompatible = !installed && (info?.hasIncompatibleVersions ?? false);
    final compatibilityHint = incompatible
        ? l10n.baota_pluginVersionCompatibility(
            info!.panelVersion,
            info.selectableVersions.first.requiredPanelVersion,
          )
        : null;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      borderRadius: 18,
      backgroundAlpha: 0.72,
      onTap: canOpen ? onOpen : null,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      accent.withValues(alpha: 0.9),
                      accent.withValues(alpha: 0.62),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.22),
                      blurRadius: 9,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ColorFiltered(
                  colorFilter: const ColorFilter.mode(
                    CupertinoColors.white,
                    BlendMode.srcIn,
                  ),
                  child: Icon(spec.icon, size: 21),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.label(context),
                            ),
                          ),
                        ),
                        if (info != null)
                          _StatusBadge(
                            label: installing
                                ? l10n.baota_pluginInstalling
                                : failed
                                ? l10n.baota_pluginInstallFailed
                                : effectivelyInstalled
                                ? l10n.baota_pluginInstalled
                                : l10n.baota_pluginNotInstalled,
                            tone: installing
                                ? _BadgeTone.pending
                                : failed
                                ? _BadgeTone.danger
                                : effectivelyInstalled
                                ? _BadgeTone.success
                                : _BadgeTone.muted,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.4,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (installing || failed) ...[
            const SizedBox(height: 10),
            _PluginInstallProgress(
              task: activeTask ?? (failed ? task : null),
              session: session,
              accent: accent,
              onOpenTasks: onOpenTasks,
            ),
          ],
          if (compatibilityHint != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: CupertinoColors.systemOrange
                    .resolveFrom(context)
                    .withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                compatibilityHint,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.35,
                  color: AppColors.secondaryLabel(context),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  _footerText(context, effectivelyInstalled, version),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ),
              // 卸载是低频且危险的操作，收进卡片右侧的“…”菜单，主按钮只留
              // 一个最该点的动作。
              if (!installing && onUninstall != null) ...[
                const SizedBox(width: 6),
                _CardMoreMenu(
                  accent: accent,
                  enabled: actionsEnabled && !busy,
                  loading: busy && busyLabel == 'uninstall',
                  label: l10n.baota_pluginUninstall,
                  onTap: onUninstall,
                ),
              ],
              if (installing) ...[
                _CardAction(
                  label: l10n.baota_pluginInstalling,
                  filled: false,
                  enabled: false,
                  onTap: null,
                ),
              ] else if (incompatible)
                Text(
                  l10n.baota_pluginVersionUnsupported,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: CupertinoColors.systemOrange.resolveFrom(context),
                  ),
                )
              else if (onInstall != null)
                _CardAction(
                  label: failed
                      ? l10n.baota_pluginRetryInstall
                      : busy
                      ? l10n.baota_pluginInstalling
                      : l10n.baota_pluginInstall,
                  filled: true,
                  enabled: actionsEnabled && !busy,
                  loading: busy && busyLabel == 'install',
                  onTap: onInstall,
                )
              else if (onRetry != null)
                _CardAction(
                  label: l10n.common_retry,
                  filled: false,
                  onTap: onRetry!,
                ),
              if (canOpen) ...[
                if (onInstall != null || onRetry != null)
                  const SizedBox(width: 6),
                _CardAction(
                  label: l10n.baota_pluginOpen,
                  filled: true,
                  enabled: actionsEnabled && !busy,
                  onTap: onOpen,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String _footerText(BuildContext context, bool installed, String version) {
    final l10n = context.l10n;
    final session = installSession;
    final task = installTask;
    final failed =
        session?.phase == _PluginInstallPhase.failed ||
        (task != null && task.isFailed);
    final installing = session != null
        ? session.isPending
        : (task != null && task.isActive);
    if (failed) {
      // 失败原因（例如面板提示“当前面板版本不支持该版本”）比状态标签更有用；
      // 完整内容仍在卡片正文的日志块里。
      final reason = _singleLine(session?.error ?? task?.message ?? '');
      if (reason.isNotEmpty) return reason;
      return version.isEmpty
          ? l10n.baota_pluginInstallFailed
          : '${l10n.baota_pluginInstallFailed} · ${l10n.baota_pluginVersion} $version';
    }
    if (installing) {
      return version.isEmpty
          ? l10n.baota_pluginInstalling
          : '${l10n.baota_pluginInstalling} · ${l10n.baota_pluginVersion} $version';
    }
    if (entry.error != null) {
      final detail = entry.error.toString().trim();
      return detail.isEmpty
          ? l10n.baota_pluginCheckFailed
          : '${l10n.baota_pluginCheckFailed} · $detail';
    }
    if (entry.info == null) return l10n.baota_pluginUnavailable;
    if (installed) {
      return version.isEmpty
          ? l10n.baota_pluginInstalled
          : '${l10n.baota_pluginVersion} $version';
    }
    return version.isEmpty
        ? l10n.baota_pluginNotInstalled
        : '${l10n.baota_pluginVersion} $version';
  }

  /// 面板日志里的首行，卡片底部只放一行可读的原因。
  static String _singleLine(String text) {
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }
}

/// 插件安装任务的实时进度：进度条 + 面板消息 + 跳转后台任务。
class _PluginInstallProgress extends StatelessWidget {
  const _PluginInstallProgress({
    required this.task,
    required this.session,
    required this.accent,
    required this.onOpenTasks,
  });

  final BaotaBackgroundTask? task;
  final _PluginInstallSession? session;
  final Color accent;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = session;
    final failed =
        state?.phase == _PluginInstallPhase.failed ||
        (task != null && task!.isFailed);
    final preparing = state?.phase == _PluginInstallPhase.preparing;
    final double? percent = failed
        ? null
        : ((preparing ? state?.downloadPercent : null) ??
              task?.progress?.toDouble());
    final barColor = failed
        ? CupertinoColors.systemRed.resolveFrom(context)
        : accent;
    final ratio = failed
        ? 1.0
        : percent == null
        ? 0.0
        : (percent.clamp(0, 100) / 100).toDouble();
    final log = state != null && state.log.trim().isNotEmpty
        ? state.log.trim()
        : (task?.log.trim() ?? '');
    final error = failed
        ? (state != null && state.error.trim().isNotEmpty
              ? state.error.trim()
              : (task != null && task!.message.trim().isNotEmpty
                    ? task!.message.trim()
                    : (task?.log.trim() ?? '')))
        : '';
    final message = task != null && task!.message.trim().isNotEmpty
        ? task!.message.trim()
        : (state != null ? state.panelMessage.trim() : '');
    final detail = error.isNotEmpty ? error : message;
    final detailLine = detail.isEmpty ? '' : detail.split('\n').first;
    final fallback = task?.name.trim().isNotEmpty == true
        ? task!.name.trim()
        : l10n.baota_pluginInstalling;
    final displayLog = log.isNotEmpty && log != detail
        ? log
        : (error.contains('\n') ? error : '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Stack(
            children: [
              Container(
                height: 5,
                color: AppColors.tertiaryBackground(context),
              ),
              FractionallySizedBox(
                widthFactor: ratio.clamp(0.0, 1.0),
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [barColor.withValues(alpha: 0.6), barColor],
                    ),
                  ),
                ),
              ),
              // 面板还没给出百分比时用一段来回移动的高光表示“进行中”。
              if (percent == null && !failed)
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: const _IndeterminateBar(),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                detailLine.isEmpty ? fallback : detailLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: failed ? barColor : AppColors.secondaryLabel(context),
                ),
              ),
            ),
            if (percent != null)
              Text(
                '${percent.toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            if (percent == null && !failed && task != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpenTasks,
                child: Text(
                  l10n.baota_mysqlViewTasks,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: CupertinoColors.activeBlue.resolveFrom(context),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (displayLog.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 140),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(context),
              borderRadius: BorderRadius.circular(9),
            ),
            child: SingleChildScrollView(
              child: Text(
                displayLog,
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
      ],
    );
  }
}

/// 不确定进度时来回滑动的高光条（面板还没给出百分比）。
class _IndeterminateBar extends StatefulWidget {
  const _IndeterminateBar();

  @override
  State<_IndeterminateBar> createState() => _IndeterminateBarState();
}

class _IndeterminateBarState extends State<_IndeterminateBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = AppColors.secondaryLabel(context).withValues(alpha: 0.45);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        return FractionallySizedBox(
          alignment: Alignment(-1 + 2 * t, 0),
          widthFactor: 0.35,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: 0),
                  color,
                  color.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({
    required this.label,
    required this.filled,
    required this.onTap,
    this.enabled = true,
    this.loading = false,
  });

  final String label;
  final bool filled;
  final VoidCallback? onTap;
  final bool enabled;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      minimumSize: Size.zero,
      color: filled ? accent.withValues(alpha: enabled ? 1 : 0.4) : null,
      borderRadius: BorderRadius.circular(10),
      onPressed: enabled ? onTap : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading) ...[
            SizedBox(
              width: 11,
              height: 11,
              child: CupertinoActivityIndicator(
                radius: 5.5,
                color: filled
                    ? CupertinoColors.white
                    : AppColors.secondaryLabel(context),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: filled
                  ? CupertinoColors.white.withValues(alpha: enabled ? 1 : 0.7)
                  : accent.withValues(alpha: enabled ? 1 : 0.45),
            ),
          ),
        ],
      ),
    );
  }
}

/// 卡片状态徽标的语气：已安装、进行中、失败、未安装。
enum _BadgeTone { success, pending, danger, muted }

/// 卡片状态徽标：圆点 + 文字，比胶囊标签更轻。
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.tone});

  final String label;
  final _BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      _BadgeTone.success => BaotaPluginPalette.climb(context),
      _BadgeTone.pending => BaotaPluginPalette.warning(context),
      _BadgeTone.danger => BaotaPluginPalette.danger(context),
      _BadgeTone.muted => AppColors.tertiaryLabel(context),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 卡片右侧的“…”菜单：卸载这类低频、危险的操作收在这里。
class _CardMoreMenu extends StatelessWidget {
  const _CardMoreMenu({
    required this.accent,
    required this.enabled,
    required this.loading,
    required this.label,
    required this.onTap,
  });

  final Color accent;
  final bool enabled;
  final bool loading;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: const Size(32, 32),
      borderRadius: BorderRadius.circular(10),
      color: AppColors.tertiaryBackground(context),
      onPressed: enabled
          ? () => showCupertinoModalPopup<void>(
              context: context,
              builder: (sheetContext) => CupertinoActionSheet(
                actions: [
                  CupertinoActionSheetAction(
                    isDestructiveAction: true,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      onTap?.call();
                    },
                    child: Text(label),
                  ),
                ],
                cancelButton: CupertinoActionSheetAction(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: Text(
                    CupertinoLocalizations.of(context).cancelButtonLabel,
                  ),
                ),
              ),
            )
          : null,
      child: loading
          ? SizedBox(
              width: 14,
              height: 14,
              child: CupertinoActivityIndicator(
                radius: 7,
                color: AppColors.secondaryLabel(context),
              ),
            )
          : Icon(
              TablerIcons.dots,
              size: 18,
              color: AppColors.secondaryLabel(
                context,
              ).withValues(alpha: enabled ? 1 : 0.45),
            ),
    );
  }
}
