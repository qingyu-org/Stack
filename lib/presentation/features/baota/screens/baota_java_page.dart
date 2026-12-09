import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_java_api.dart';
import '../../../../data/dto/baota/baota_extra_dtos.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/app_notice_sheet.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

/// Java 项目（Spring Boot / Tomcat）：启停、重启、日志与详情。
class BaotaJavaPage extends ConsumerStatefulWidget {
  const BaotaJavaPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaJavaPage> createState() => _BaotaJavaPageState();
}

class _BaotaJavaPageState extends ConsumerState<BaotaJavaPage> {
  String? _busyName;

  Future<BaotaJavaApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaJavaApi(client);
  }

  Future<void> _refresh() async {
    ref.invalidate(baotaJavaProjectsProvider(widget.serverId));
    try {
      await ref.read(baotaJavaProjectsProvider(widget.serverId).future);
    } catch (_) {
      // 错误状态由页面展示。
    }
  }

  Future<bool> _run(
    BaotaJavaProject project,
    Future<void> Function(BaotaJavaApi api) action,
  ) async {
    final l10n = context.l10n;
    setState(() => _busyName = project.name);
    try {
      final api = await _api();
      await action(api);
      if (!mounted) return false;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      await _refresh();
      return true;
    } catch (error) {
      if (!mounted) return false;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
      return false;
    } finally {
      if (mounted) setState(() => _busyName = null);
    }
  }

  Future<void> _create() async {
    final l10n = context.l10n;
    final nameController = TextEditingController();
    final jarController = TextEditingController();
    final jdkController = TextEditingController();
    final userController = TextEditingController(text: 'root');
    final portController = TextEditingController();
    final domainsController = TextEditingController();
    final remarkController = TextEditingController();
    try {
      final api = await _api();
      List<BaotaJdk> jdks = const [];
      try {
        jdks = (await api.getJdks()).where((jdk) => jdk.isInstalled).toList();
      } catch (_) {
        // 读取 JDK 列表失败时仍允许手动填写路径。
      }
      if (jdks.isNotEmpty) jdkController.text = jdks.first.path;
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_javaCreate,
          subtitle: l10n.baota_javaCreateHint,
          icon: TablerIcons.rocket,
          fields: [
            PanelFormField(
              controller: nameController,
              label: l10n.baota_javaName,
              placeholder: 'my-app',
              autofocus: true,
            ),
            PanelFormField(
              controller: jarController,
              label: l10n.baota_javaJar,
              placeholder: '/www/wwwroot/my-app/app.jar',
            ),
            PanelFormField(
              controller: jdkController,
              label: l10n.baota_javaJdk,
              placeholder: '/www/server/java/jdk-17/bin/java',
            ),
            PanelFormField(
              controller: userController,
              label: l10n.baota_javaRunUser,
              placeholder: 'root',
            ),
            PanelFormField(
              controller: portController,
              label: l10n.baota_javaPort,
              placeholder: '8080',
              keyboardType: TextInputType.number,
            ),
            PanelFormField(
              controller: domainsController,
              label: l10n.baota_javaDomains,
              placeholder: l10n.baota_javaDomainsHint,
              maxLines: 3,
            ),
            PanelFormField(
              controller: remarkController,
              label: l10n.baota_javaRemark,
            ),
          ],
          submitLabel: l10n.common_create,
          onSubmit: () async {
            final name = nameController.text.trim();
            final jar = jarController.text.trim();
            final jdk = jdkController.text.trim();
            if (name.isEmpty || jar.isEmpty || jdk.isEmpty) {
              showAppErrorToast(l10n.baota_javaInvalid);
              return false;
            }
            final domains = domainsController.text
                .split(RegExp(r'[\n,，\s]+'))
                .map((value) => value.trim())
                .where((value) => value.isNotEmpty)
                .toList(growable: false);
            setState(() => _busyName = name);
            try {
              await api.createSpringBootProject(
                name: name,
                jarPath: jar,
                jdkPath: jdk,
                runUser: userController.text.trim().isEmpty
                    ? 'root'
                    : userController.text.trim(),
                remark: remarkController.text.trim(),
                port: int.tryParse(portController.text.trim()),
                domains: domains,
              );
              if (!mounted) return false;
              showAppSuccessToast(l10n.baota_javaCreateSuccess);
              await _refresh();
              return true;
            } catch (error) {
              if (!mounted) return false;
              showAppErrorToast(
                l10n.baota_operationFailed,
                description: '$error',
              );
              return false;
            } finally {
              if (mounted) setState(() => _busyName = null);
            }
          },
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      nameController.dispose();
      jarController.dispose();
      jdkController.dispose();
      userController.dispose();
      portController.dispose();
      domainsController.dispose();
      remarkController.dispose();
    }
  }

  Future<void> _openActions(BaotaJavaProject project) async {
    final l10n = context.l10n;
    final running = project.running;
    final actions = <AppChoiceAction<String>>[
      if (running != true)
        AppChoiceAction(
          label: l10n.baota_javaStart,
          value: 'start',
          icon: TablerIcons.player_play,
        ),
      if (running != false)
        AppChoiceAction(
          label: l10n.baota_javaStop,
          value: 'stop',
          icon: TablerIcons.player_stop,
        ),
      AppChoiceAction(
        label: l10n.baota_javaRestart,
        value: 'restart',
        icon: TablerIcons.refresh,
      ),
      AppChoiceAction(
        label: l10n.baota_javaLogs,
        value: 'logs',
        icon: TablerIcons.file_text,
      ),
      AppChoiceAction(
        label: l10n.baota_javaDetails,
        value: 'details',
        icon: TablerIcons.info_circle,
      ),
      AppChoiceAction(
        label: l10n.baota_javaForceStop,
        value: 'force-stop',
        icon: TablerIcons.bolt,
        destructive: true,
      ),
      AppChoiceAction(
        label: l10n.baota_javaRemove,
        value: 'remove',
        icon: TablerIcons.trash,
        destructive: true,
      ),
    ];
    final action = await showAppChoiceSheet<String>(
      context,
      title: project.name,
      subtitle: [
        if (project.projectType.isNotEmpty) project.projectType,
        if (project.port.isNotEmpty) '${l10n.baota_javaPort} ${project.port}',
      ].join(' · '),
      actions: actions,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'start':
        await _run(project, (api) => api.start(project.name));
      case 'stop':
        await _run(project, (api) => api.stop(project.name));
      case 'restart':
        await _run(project, (api) => api.restart(project.name));
      case 'force-stop':
        await _run(project, (api) => api.forceStop(project.name));
      case 'logs':
        Navigator.of(context).push(
          CupertinoPageRoute<void>(
            builder: (_) => _JavaLogsPage(
              serverId: widget.serverId,
              projectName: project.name,
            ),
          ),
        );
      case 'details':
        await _showDetails(project);
      case 'remove':
        await _remove(project);
    }
  }

  Future<void> _showDetails(BaotaJavaProject project) async {
    final l10n = context.l10n;
    try {
      final api = await _api();
      final info = await api.getProjectInfo(project.name);
      if (!mounted) return;
      final lines = <String>[
        if (project.projectType.isNotEmpty)
          '${l10n.baota_javaType}: ${project.projectType}',
        if (project.port.isNotEmpty)
          '${l10n.baota_javaPort}: ${project.port}',
        if (project.pid.isNotEmpty) 'PID: ${project.pid}',
        if (project.javaVersion.isNotEmpty)
          'JDK: ${project.javaVersion}',
        ...info.entries.take(20).map((e) => '${e.key}: ${e.value}'),
      ];
      await showActionSheet<void>(
        context: context,
        builder: (_) => AppNoticeSheet(
          title: project.name,
          content: lines.isEmpty ? l10n.common_unknown : lines.join('\n'),
          icon: TablerIcons.coffee,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    }
  }

  Future<void> _remove(BaotaJavaProject project) async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_javaRemove,
      content: l10n.baota_javaRemoveConfirm(project.name),
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed) return;
    await _run(project, (api) => api.remove(project.name));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final projects = ref.watch(baotaJavaProjectsProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_javaTitle,
      trailingBuilder: (isDark, isOverlapping) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _busyName == null ? _create : null,
            child: const Icon(TablerIcons.plus, size: 20),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _refresh,
            child: const Icon(TablerIcons.refresh, size: 20),
          ),
        ],
      ),
      body: projects.when(
        loading: () => const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: PanelListSkeleton(itemCount: 5, itemHeight: 84),
        ),
        error: (error, _) => BaotaErrorView(
          error: error,
          onRetry: () =>
              ref.invalidate(baotaJavaProjectsProvider(widget.serverId)),
        ),
        data: (items) {
          if (items.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
              children: [
                AppEmptyState(
                  icon: TablerIcons.coffee,
                  title: l10n.baota_javaEmpty,
                  actionLabel: l10n.common_refresh,
                  onAction: _refresh,
                ),
              ],
            );
          }
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              FrostedScaffold.contentTopPadding(context) + 6,
              16,
              32,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final project = items[index];
              return _JavaProjectCard(
                project: project,
                busy: _busyName == project.name,
                onTap: () => _openActions(project),
              );
            },
          );
        },
      ),
    );
  }
}

class _JavaProjectCard extends StatelessWidget {
  const _JavaProjectCard({
    required this.project,
    required this.busy,
    required this.onTap,
  });

  final BaotaJavaProject project;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final meta = [
      if (project.projectType.isNotEmpty) project.projectType,
      if (project.port.isNotEmpty) '${l10n.baota_javaPort} ${project.port}',
      if (project.pid.isNotEmpty) 'PID ${project.pid}',
    ].join(' · ');
    return PanelListCard(
      onTap: busy ? null : onTap,
      child: Row(
        children: [
          Icon(
            TablerIcons.coffee,
            size: 20,
            color: CupertinoColors.systemOrange.resolveFrom(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const CupertinoActivityIndicator(radius: 7)
          else
            StatusPill(
              label: project.running == null
                  ? l10n.common_unknown
                  : project.running!
                  ? l10n.baota_statusRunning
                  : l10n.baota_statusStopped,
              active: project.running,
            ),
        ],
      ),
    );
  }
}

class _JavaLogsPage extends ConsumerStatefulWidget {
  const _JavaLogsPage({required this.serverId, required this.projectName});

  final int serverId;
  final String projectName;

  @override
  ConsumerState<_JavaLogsPage> createState() => _JavaLogsPageState();
}

class _JavaLogsPageState extends ConsumerState<_JavaLogsPage> {
  List<String> _files = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final files = await BaotaJavaApi(client).getLogFiles(
        widget.projectName,
      );
      if (!mounted) return;
      setState(() {
        _files = files;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _openFile(String file) async {
    final l10n = context.l10n;
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final text = await BaotaJavaApi(client).getLogData(
        name: widget.projectName,
        file: file,
      );
      if (!mounted) return;
      Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => _JavaLogViewerPage(title: file, text: text),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FrostedScaffold(
      title: l10n.baota_javaLogs,
      body: _loading
          ? const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: PanelListSkeleton(itemCount: 4, itemHeight: 56),
            )
          : _error != null
          ? BaotaErrorView(error: _error!, onRetry: _load)
          : _files.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
              children: [
                AppEmptyState(
                  icon: TablerIcons.file_text,
                  title: l10n.baota_javaNoLogs,
                  actionLabel: l10n.common_refresh,
                  onAction: _load,
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                FrostedScaffold.contentTopPadding(context) + 6,
                16,
                32,
              ),
              itemCount: _files.length,
              itemBuilder: (context, index) {
                final file = _files[index];
                return PanelListCard(
                  onTap: () => _openFile(file),
                  child: Row(
                    children: [
                      Icon(
                        TablerIcons.file_text,
                        size: 18,
                        color: AppColors.secondaryLabel(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          file,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.label(context),
                          ),
                        ),
                      ),
                      Icon(
                        TablerIcons.chevron_right,
                        size: 16,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _JavaLogViewerPage extends StatelessWidget {
  const _JavaLogViewerPage({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return FrostedScaffold(
      title: title,
      body: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 6,
          16,
          32,
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.5,
            fontFamily: 'monospace',
            color: AppColors.label(context),
          ),
        ),
      ),
    );
  }
}
