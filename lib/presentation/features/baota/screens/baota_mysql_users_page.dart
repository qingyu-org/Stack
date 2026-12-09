import 'dart:math';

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
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/frosted_overlay_menu.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../providers/baota_providers.dart';

/// MySQL 用户管理：按“用户 + 主机”展开，删除时精确到主机。
class BaotaMysqlUsersPage extends ConsumerStatefulWidget {
  const BaotaMysqlUsersPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaMysqlUsersPage> createState() =>
      _BaotaMysqlUsersPageState();
}

class _BaotaMysqlUsersPageState extends ConsumerState<BaotaMysqlUsersPage> {
  final Set<String> _busy = {};

  Future<BaotaDatabaseApi> _api() async {
    final client = await ref.read(baotaClientProvider(widget.serverId).future);
    return BaotaDatabaseApi(client);
  }

  void _refresh() {
    ref.invalidate(baotaMysqlUsersProvider(widget.serverId));
  }

  String _key(BaotaMysqlUser user, BaotaMysqlHost host) =>
      '${user.name}@${host.host}';

  Future<void> _openCreate() async {
    final l10n = context.l10n;
    final nameController = TextEditingController();
    final passwordController = TextEditingController();
    final hostController = TextEditingController(text: '%');
    try {
      final saved = await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_mysqlUserAdd,
          subtitle: l10n.baota_mysqlUserHint,
          icon: TablerIcons.user_plus,
          fields: [
            PanelFormField(
              controller: nameController,
              label: l10n.baota_mysqlUsername,
              autofocus: true,
            ),
            PanelFormField(
              controller: passwordController,
              label: l10n.baota_mysqlPassword,
              obscure: true,
            ),
            PanelFormField(
              controller: hostController,
              label: l10n.baota_mysqlHost,
              placeholder: l10n.baota_mysqlHostHint,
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
            final password = passwordController.text;
            final host = hostController.text.trim();
            if (name.isEmpty ||
                name.length > 16 ||
                password.length < 8 ||
                host.isEmpty) {
              showAppErrorToast(l10n.baota_mysqlUserInvalid);
              return false;
            }
            await (await _api()).addMysqlUser(
              username: name,
              password: password,
              host: host,
            );
            _refresh();
            return true;
          },
        ),
      );
      if (saved == true && mounted) {
        showAppSuccessToast(l10n.baota_mysqlUserCreated);
      }
    } finally {
      nameController.dispose();
      passwordController.dispose();
      hostController.dispose();
    }
  }

  Future<void> _openActions(BaotaMysqlUser user, BaotaMysqlHost host) async {
    final l10n = context.l10n;
    final action = await showAppChoiceSheet<String>(
      context,
      title: user.name,
      subtitle: host.host,
      actions: [
        AppChoiceAction(
          label: l10n.common_delete,
          icon: TablerIcons.trash,
          value: 'delete',
          destructive: true,
        ),
      ],
    );
    if (!mounted || action != 'delete') return;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.common_delete,
      content: l10n.baota_mysqlUserDeleteConfirm(user.name, host.host),
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final key = _key(user, host);
    setState(() => _busy.add(key));
    try {
      await (await _api()).deleteMysqlUser(
        username: user.name,
        host: host.host,
      );
      if (!mounted) return;
      showAppSuccessToast(l10n.baota_mysqlUserDeleted);
      _refresh();
    } catch (error) {
      if (!mounted) return;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(baotaMysqlUsersProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_mysqlUsers,
      trailingBuilder: (isDark, isOverlapping) => FrostedOverlayMenuButton(
        label: l10n.serverDetail_menu,
        isDark: isDark,
        isOverlapping: isOverlapping,
        items: [
          FrostedMenuItem(
            text: l10n.baota_mysqlUserAdd,
            icon: TablerIcons.user_plus,
            action: _openCreate,
          ),
          FrostedMenuItem(
            text: l10n.common_refresh,
            icon: TablerIcons.refresh,
            action: _refresh,
          ),
        ],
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
                itemCount: 4,
                itemHeight: 68,
                padding: EdgeInsets.zero,
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Text(
                    '$error',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryLabel(context),
                    ),
                  ),
                ),
              ),
              data: (users) {
                final rows = <(BaotaMysqlUser, BaotaMysqlHost)>[
                  for (final user in users)
                    if (user.hosts.isEmpty)
                      (user, const BaotaMysqlHost(host: '—'))
                    else
                      for (final host in user.hosts) (user, host),
                ];
                return SliverList.list(
                  children: [
                    _AddTile(
                      label: l10n.baota_mysqlUserAdd,
                      onTap: _openCreate,
                    ),
                    const SizedBox(height: 10),
                    if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48),
                        child: Center(
                          child: Text(
                            l10n.baota_mysqlUserEmpty,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.secondaryLabel(context),
                            ),
                          ),
                        ),
                      )
                    else
                      for (final row in rows)
                        _MysqlUserCard(
                          user: row.$1,
                          host: row.$2,
                          busy: _busy.contains(_key(row.$1, row.$2)),
                          onTap: row.$2.host == '—'
                              ? null
                              : () => _openActions(row.$1, row.$2),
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

class _MysqlUserCard extends StatelessWidget {
  const _MysqlUserCard({
    required this.user,
    required this.host,
    required this.busy,
    required this.onTap,
  });

  final BaotaMysqlUser user;
  final BaotaMysqlHost host;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = CupertinoColors.systemIndigo.resolveFrom(context);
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
              child: Icon(TablerIcons.user, size: 19, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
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
                    '${l10n.baota_mysqlHost}: ${host.host}',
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
            if (busy)
              const CupertinoActivityIndicator(radius: 8)
            else if (host.host != '—')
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
      'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#%^*-_';
  final random = Random.secure();
  return List.generate(16, (_) => chars[random.nextInt(chars.length)]).join();
}
