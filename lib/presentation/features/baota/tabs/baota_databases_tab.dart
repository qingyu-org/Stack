import 'dart:math';

import 'package:flutter/services.dart';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_database_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_action_components.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_notice_sheet.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../providers/baota_providers.dart';
import '../screens/baota_database_status_page.dart';
import '../screens/baota_mysql_users_page.dart';
import '../screens/baota_tasks_page.dart';
import '../widgets/baota_state_views.dart';
import '../widgets/baota_mysql_service_panel.dart';

class BaotaDatabasesTab extends ConsumerStatefulWidget {
  const BaotaDatabasesTab({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaDatabasesTab> createState() => _BaotaDatabasesTabState();
}

class _BaotaDatabasesTabState extends ConsumerState<BaotaDatabasesTab> {
  final Set<String> _busy = {};

  Future<void> _refresh() async {
    ref.invalidate(baotaDatabasesProvider(widget.serverId));
    ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
    ref.invalidate(baotaBackgroundTasksProvider(widget.serverId));
    await ref.read(baotaDatabasesProvider(widget.serverId).future);
  }

  Future<BaotaDatabaseApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaDatabaseApi(client);
  }

  String _key(BaotaDatabase item) => item.id.isNotEmpty ? item.id : item.name;

  Future<void> _openActions(BaotaDatabase item) async {
    final l10n = context.l10n;
    final action = await showActionSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (sheetContext) => ActionSheetScaffold(
        isAdaptive: true,
        isFloating: true,
        showHandle: false,
        infoCard: _DatabaseInfoCard(item: item),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                l10n.baota_databaseActions,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryLabel(sheetContext),
                ),
              ),
            ),
            AppActionGroup(
              children: [
                AppActionRow(
                  icon: TablerIcons.cloud_upload,
                  iconColor: CupertinoColors.systemBlue,
                  title: l10n.baota_databaseBackupNow,
                  subtitle: Text(l10n.baota_databaseBackupSubtitle),
                  onTap: () => Navigator.of(sheetContext).pop('backup'),
                ),
                AppActionRow(
                  icon: TablerIcons.users,
                  iconColor: CupertinoColors.systemTeal,
                  title: l10n.baota_mysqlUsers,
                  subtitle: Text(l10n.baota_mysqlUsersSubtitle),
                  onTap: () => Navigator.of(sheetContext).pop('users'),
                ),
                AppActionRow(
                  icon: TablerIcons.info_circle,
                  iconColor: CupertinoColors.systemIndigo,
                  title: l10n.baota_databaseInfo,
                  subtitle: Text(l10n.baota_databaseInfoSubtitle),
                  onTap: () => Navigator.of(sheetContext).pop('info'),
                ),
                AppActionRow(
                  icon: TablerIcons.copy,
                  iconColor: CupertinoColors.systemIndigo,
                  title: l10n.baota_databaseCopyName,
                  subtitle: Text(item.name),
                  onTap: () => Navigator.of(sheetContext).pop('copy'),
                ),
                AppActionRow(
                  icon: TablerIcons.trash,
                  iconColor: CupertinoColors.systemRed,
                  isDestructive: true,
                  title: l10n.common_delete,
                  subtitle: Text(l10n.baota_databaseDeleteSubtitle),
                  onTap: () => Navigator.of(sheetContext).pop('delete'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(vertical: 9),
              minimumSize: Size.zero,
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: Text(
                l10n.common_cancel,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.secondaryLabel(sheetContext),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'backup':
        await _backup(item);
      case 'info':
        await _showInfo(item);
      case 'users':
        _openMysqlUsers();
      case 'copy':
        await Clipboard.setData(ClipboardData(text: item.name));
        if (mounted) showAppSuccessToast(l10n.common_copiedToClipboard);
      case 'delete':
        final confirmed = await showAppConfirmSheet(
          context,
          title: l10n.common_delete,
          content: l10n.baota_databaseDeleteConfirm(item.name),
          icon: TablerIcons.trash,
          confirmText: l10n.common_delete,
          destructive: true,
        );
        if (!confirmed || !mounted) return;
        await _delete(item);
    }
  }

  Future<void> _backup(BaotaDatabase item) async {
    if (item.id.isEmpty) {
      showAppErrorToast(context.l10n.baota_operationFailed);
      return;
    }
    final l10n = context.l10n;
    final key = _key(item);
    setState(() => _busy.add(key));
    try {
      final api = await _api();
      await api.backupDatabase(item.id);
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_databaseBackupStarted);
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _delete(BaotaDatabase item) async {
    if (item.id.isEmpty) {
      showAppErrorToast(context.l10n.baota_operationFailed);
      return;
    }
    final l10n = context.l10n;
    final key = _key(item);
    setState(() => _busy.add(key));
    try {
      final api = await _api();
      await api.deleteDatabase(
        id: item.id,
        name: item.name,
        username: item.username,
      );
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_databaseDeleted);
      ref.invalidate(baotaDatabasesProvider(widget.serverId));
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  void _openMysqlUsers() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaMysqlUsersPage(serverId: widget.serverId),
      ),
    );
  }

  void _openStatus() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => BaotaDatabaseStatusPage(serverId: widget.serverId),
      ),
    );
  }

  Future<void> _showInfo(BaotaDatabase item) async {
    final l10n = context.l10n;
    try {
      final api = await _api();
      final info = await api.getDatabaseInfo(item.name);
      if (!mounted) return;
      final tables = info.tables;
      final lines = <String>[
        '${l10n.baota_databaseDataSize}: '
            '${info.dataSize.isEmpty ? '—' : info.dataSize}',
        l10n.baota_databaseTables('${tables.length}'),
        if (tables.isNotEmpty) '',
        ...tables.take(30),
        if (tables.length > 30) '…',
      ];
      await showActionSheet<void>(
        context: context,
        builder: (_) => AppNoticeSheet(
          title: item.name,
          content: lines.join('\n'),
          icon: TablerIcons.database,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    }
  }

  Future<void> _openCreate() async {
    final l10n = context.l10n;
    final nameController = TextEditingController();
    final userController = TextEditingController();
    final passwordController = TextEditingController();
    final remarkController = TextEditingController();
    try {
      final saved = await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_databaseAdd,
          subtitle: l10n.baota_databaseAddHint,
          icon: TablerIcons.database_plus,
          fields: [
            PanelFormField(
              controller: nameController,
              label: l10n.baota_databaseName,
              placeholder: 'app_db',
              autofocus: true,
            ),
            PanelFormField(
              controller: userController,
              label: l10n.baota_databaseUser,
              placeholder: l10n.baota_databaseUserHint,
            ),
            PanelFormField(
              controller: passwordController,
              label: l10n.baota_databasePassword,
              obscure: true,
            ),
            PanelFormField(
              controller: remarkController,
              label: l10n.baota_databaseRemark,
            ),
          ],
          footer: Align(
            alignment: Alignment.centerLeft,
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              color: CupertinoColors.activeBlue
                  .resolveFrom(context)
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(9),
              onPressed: () {
                passwordController.text = _generatePassword();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(TablerIcons.key, size: 13),
                  const SizedBox(width: 4),
                  Text(
                    l10n.baota_databaseGeneratePassword,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          submitLabel: l10n.common_create,
          onSubmit: () async {
            final name = nameController.text.trim();
            final user = userController.text.trim();
            final password = passwordController.text;
            final effectiveUser = user.isEmpty ? name : user;
            if (!RegExp(r'^[\w.-]{2,64}$').hasMatch(name) ||
                effectiveUser.length > 16 ||
                password.length < 8) {
              showAppErrorToast(l10n.baota_databaseInvalid);
              return false;
            }
            final api = await _api();
            await api.createDatabase(
              name: name,
              username: effectiveUser,
              password: password,
              remark: remarkController.text,
            );
            ref.invalidate(baotaDatabasesProvider(widget.serverId));
            ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
            return true;
          },
        ),
      );
      if (saved == true && mounted) {
        showAppSuccessToast(l10n.baota_databaseCreated);
      }
    } finally {
      nameController.dispose();
      userController.dispose();
      passwordController.dispose();
      remarkController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final databases = ref.watch(baotaDatabasesProvider(widget.serverId));
    return databases.when(
      loading: () => const BaotaLoadingView(),
      error: (error, _) => BaotaErrorView(
        error: error,
        onRetry: () {
          ref.invalidate(baotaDatabasesProvider(widget.serverId));
          ref.invalidate(baotaDatabaseServiceProvider(widget.serverId));
        },
      ),
      data: (items) {
        final serviceState = ref
            .watch(baotaDatabaseServiceProvider(widget.serverId))
            .valueOrNull;
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: _refresh),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              sliver: SliverList.list(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _AddTile(
                          label: l10n.baota_databaseAdd,
                          onTap: _openCreate,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _NavTile(
                          label: l10n.baota_mysqlUsers,
                          icon: TablerIcons.users,
                          onTap: _openMysqlUsers,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _NavTile(
                          label: l10n.baota_databaseStatus,
                          icon: TablerIcons.activity,
                          onTap: _openStatus,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (serviceState != null) ...[
                    BaotaMysqlServicePanel(
                      serverId: widget.serverId,
                      onOpenTasks: () => Navigator.of(context).push(
                        CupertinoPageRoute<void>(
                          builder: (_) =>
                              BaotaTasksPage(serverId: widget.serverId),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (items.isEmpty)
                    if (serviceState == null || serviceState.installed)
                      _InlineEmpty(
                        text: serviceState == null
                            ? l10n.baota_databasesEmpty
                            : (serviceState.running
                                  ? l10n.baota_databasesEmpty
                                  : l10n.baota_databaseServiceStopped),
                      )
                    else
                      const SizedBox.shrink()
                  else
                    for (final item in items)
                      _DatabaseCard(
                        item: item,
                        busy: _busy.contains(_key(item)),
                        onTap: () => _openActions(item),
                      ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DatabaseInfoCard extends StatelessWidget {
  const _DatabaseInfoCard({required this.item});

  final BaotaDatabase item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: CupertinoColors.systemTeal
                  .resolveFrom(context)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              TablerIcons.database,
              size: 21,
              color: CupertinoColors.systemTeal.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.label(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (item.type.isNotEmpty) item.type,
                    if (item.username.isNotEmpty)
                      '${l10n.baota_databaseUser}: ${item.username}',
                    if (item.remark.isNotEmpty) item.remark,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      minimumSize: Size.zero,
      color: CupertinoColors.activeBlue
          .resolveFrom(context)
          .withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(TablerIcons.plus, size: 15),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

/// 与新建按钮并排的次级入口（例如 MySQL 用户管理）。
class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = CupertinoColors.systemIndigo.resolveFrom(context);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      minimumSize: Size.zero,
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: AppColors.secondaryLabel(context),
          ),
        ),
      ),
    );
  }
}

class _DatabaseCard extends StatelessWidget {
  const _DatabaseCard({
    required this.item,
    required this.busy,
    required this.onTap,
  });

  final BaotaDatabase item;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = CupertinoColors.systemTeal.resolveFrom(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.secondaryBackground(context).withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.14),
          width: 0.5,
        ),
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.all(12),
        borderRadius: BorderRadius.circular(14),
        onPressed: busy ? null : onTap,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(TablerIcons.database, size: 19, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (item.type.isNotEmpty) item.type.toUpperCase(),
                      if (item.username.isNotEmpty)
                        '${l10n.baota_databaseUser}: ${item.username}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                  if (item.remark.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.remark,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (busy)
              const CupertinoActivityIndicator(radius: 8)
            else
              Icon(
                CupertinoIcons.chevron_right,
                size: 15,
                color: AppColors.tertiaryLabel(context),
              ),
          ],
        ),
      ),
    );
  }
}

String _generatePassword() {
  const chars =
      'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789!@#%^&*';
  final random = Random.secure();
  return List.generate(16, (_) => chars[random.nextInt(chars.length)]).join();
}
