import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_ftp_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/app_choice_sheet.dart';
import '../../../common/components/app_confirm_sheet.dart';
import '../../../common/components/app_empty_state.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_form_sheet.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/panel_list_skeleton.dart';
import '../../../common/components/status_pill.dart';
import '../providers/baota_providers.dart';
import '../widgets/baota_state_views.dart';

/// FTP 账户管理：新建、启停、改密、限制与端口设置。
class BaotaFtpPage extends ConsumerStatefulWidget {
  const BaotaFtpPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaFtpPage> createState() => _BaotaFtpPageState();
}

class _BaotaFtpPageState extends ConsumerState<BaotaFtpPage> {
  String? _busyId;

  Future<void> _refresh() async {
    ref.invalidate(baotaFtpUsersProvider(widget.serverId));
    try {
      await ref.read(baotaFtpUsersProvider(widget.serverId).future);
    } catch (_) {
      // 错误状态由页面展示。
    }
  }

  Future<bool> _run(
    Future<void> Function(BaotaFtpApi api) action, {
    String? busyId,
  }) async {
    final l10n = context.l10n;
    setState(() => _busyId = busyId);
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      await action(BaotaFtpApi(client));
      if (!mounted) return false;
      showAppSuccessToast(l10n.baota_operationSucceeded);
      await _refresh();
      return true;
    } catch (error) {
      if (!mounted) return false;
      showAppErrorToast(l10n.baota_operationFailed, description: '$error');
      return false;
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _create() async {
    final l10n = context.l10n;
    final nameController = TextEditingController();
    final passwordController = TextEditingController();
    final pathController = TextEditingController();
    final remarkController = TextEditingController();
    try {
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_ftpAdd,
          subtitle: l10n.baota_ftpAddHint,
          icon: TablerIcons.folder_plus,
          fields: [
            PanelFormField(
              controller: nameController,
              label: l10n.baota_ftpUsername,
              placeholder: 'ftp_user',
              autofocus: true,
            ),
            PanelFormField(
              controller: passwordController,
              label: l10n.baota_ftpPassword,
              obscure: true,
            ),
            PanelFormField(
              controller: pathController,
              label: l10n.baota_ftpPath,
              placeholder: '/www/wwwroot/example.com',
            ),
            PanelFormField(
              controller: remarkController,
              label: l10n.baota_ftpRemark,
            ),
          ],
          submitLabel: l10n.common_create,
          onSubmit: () async {
            final name = nameController.text.trim();
            final password = passwordController.text;
            final path = pathController.text.trim();
            if (name.isEmpty) {
              showAppErrorToast(l10n.baota_ftpUsername);
              return false;
            }
            if (password.length < 6) {
              showAppErrorToast(l10n.baota_ftpPasswordHint);
              return false;
            }
            if (path.isEmpty) {
              showAppErrorToast(l10n.baota_ftpPath);
              return false;
            }
            return _run(
              (api) => api.addUser(
                username: name,
                ftpPassword: password,
                path: path,
                remark: remarkController.text.trim(),
              ),
            );
          },
        ),
      );
    } finally {
      nameController.dispose();
      passwordController.dispose();
      pathController.dispose();
      remarkController.dispose();
    }
  }

  Future<void> _setPort() async {
    final l10n = context.l10n;
    final portController = TextEditingController(text: '21');
    try {
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_ftpSetPort,
          subtitle: l10n.baota_ftpPortHint,
          icon: TablerIcons.plug,
          fields: [
            PanelFormField(
              controller: portController,
              label: l10n.baota_ftpPort,
              placeholder: '21',
              keyboardType: TextInputType.number,
              autofocus: true,
            ),
          ],
          submitLabel: l10n.common_save,
          onSubmit: () async {
            final port = int.tryParse(portController.text.trim());
            if (port == null || port <= 0 || port > 65535) {
              showAppErrorToast(l10n.baota_ftpPort);
              return false;
            }
            return _run((api) => api.setPort(port));
          },
        ),
      );
    } finally {
      portController.dispose();
    }
  }

  Future<void> _showActions(BaotaFtpUser user) async {
    final l10n = context.l10n;
    final action = await showAppChoiceSheet<String>(
      context,
      title: user.name,
      subtitle: user.path,
      actions: [
        AppChoiceAction(
          label: user.active ? l10n.baota_ftpDisable : l10n.baota_ftpEnable,
          value: 'toggle',
          icon: user.active
              ? TablerIcons.player_pause
              : TablerIcons.player_play,
        ),
        AppChoiceAction(
          label: l10n.baota_ftpChangePassword,
          value: 'pwd',
          icon: TablerIcons.key,
        ),
        AppChoiceAction(
          label: l10n.baota_ftpAccess,
          value: 'access',
          icon: TablerIcons.gauge,
        ),
        AppChoiceAction(
          label: l10n.baota_ftpDelete,
          value: 'delete',
          icon: TablerIcons.trash,
          destructive: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'toggle':
        await _run(
          (api) => api.setStatus(
            id: user.id,
            username: user.name,
            enabled: !user.active,
          ),
          busyId: user.id,
        );
      case 'pwd':
        await _changePassword(user);
      case 'access':
        await _editAccess(user);
      case 'delete':
        await _delete(user);
    }
  }

  Future<void> _changePassword(BaotaFtpUser user) async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    try {
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_ftpChangePassword,
          subtitle: user.name,
          icon: TablerIcons.key,
          fields: [
            PanelFormField(
              controller: controller,
              label: l10n.baota_ftpNewPassword,
              obscure: true,
              autofocus: true,
            ),
          ],
          submitLabel: l10n.common_save,
          onSubmit: () async {
            final password = controller.text;
            if (password.length < 6) {
              showAppErrorToast(l10n.baota_ftpPasswordHint);
              return false;
            }
            return _run(
              (api) => api.setUserPassword(
                id: user.id,
                username: user.name,
                newPassword: password,
              ),
              busyId: user.id,
            );
          },
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _editAccess(BaotaFtpUser user) async {
    final l10n = context.l10n;
    final downloadController = TextEditingController();
    final uploadController = TextEditingController();
    final sizeController = TextEditingController();
    try {
      await showActionSheet<bool>(
        context: context,
        builder: (_) => PanelFormSheet(
          title: l10n.baota_ftpAccess,
          subtitle: l10n.baota_ftpAccessHint,
          icon: TablerIcons.gauge,
          fields: [
            PanelFormField(
              controller: downloadController,
              label: l10n.baota_ftpDownloadBandwidth,
              placeholder: '0KB',
            ),
            PanelFormField(
              controller: uploadController,
              label: l10n.baota_ftpUploadBandwidth,
              placeholder: '0KB',
            ),
            PanelFormField(
              controller: sizeController,
              label: l10n.baota_ftpMaxSize,
              placeholder: '0MB',
            ),
          ],
          submitLabel: l10n.common_save,
          onSubmit: () {
            return _run(
              (api) => api.setAccess(
                username: user.name,
                downloadBandwidth: downloadController.text.trim(),
                uploadBandwidth: uploadController.text.trim(),
                maxSize: sizeController.text.trim(),
              ),
              busyId: user.id,
            );
          },
        ),
      );
    } finally {
      downloadController.dispose();
      uploadController.dispose();
      sizeController.dispose();
    }
  }

  Future<void> _delete(BaotaFtpUser user) async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirmSheet(
      context,
      title: l10n.baota_ftpDelete,
      content: l10n.baota_ftpDeleteConfirm(user.name),
      icon: TablerIcons.trash,
      confirmText: l10n.common_delete,
      destructive: true,
    );
    if (!confirmed) return;
    await _run(
      (api) => api.deleteUser(id: user.id, username: user.name),
      busyId: user.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final users = ref.watch(baotaFtpUsersProvider(widget.serverId));
    return FrostedScaffold(
      title: l10n.baota_ftpTitle,
      trailingBuilder: (isDark, isOverlapping) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _setPort,
            child: const Icon(TablerIcons.settings, size: 19),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _create,
            child: const Icon(TablerIcons.plus, size: 20),
          ),
        ],
      ),
      body: users.when(
        loading: () => const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: PanelListSkeleton(itemCount: 5, itemHeight: 84),
        ),
        error: (error, _) => BaotaErrorView(
          error: error,
          onRetry: () =>
              ref.invalidate(baotaFtpUsersProvider(widget.serverId)),
        ),
        data: (items) {
          if (items.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
              children: [
                AppEmptyState(
                  icon: TablerIcons.folder,
                  title: l10n.baota_ftpEmpty,
                  actionLabel: l10n.common_refresh,
                  onAction: _refresh,
                ),
              ],
            );
          }
          return ListView.separated(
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
            separatorBuilder: (_, _) => const SizedBox(height: 2),
            itemBuilder: (context, index) {
              final user = items[index];
              return _FtpUserCard(
                user: user,
                busy: _busyId == user.id,
                onTap: () => _showActions(user),
              );
            },
          );
        },
      ),
    );
  }
}

class _FtpUserCard extends StatelessWidget {
  const _FtpUserCard({
    required this.user,
    required this.busy,
    required this.onTap,
  });

  final BaotaFtpUser user;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelListCard(
      onTap: busy ? null : onTap,
      child: Row(
        children: [
          Icon(
            TablerIcons.folder,
            size: 20,
            color: CupertinoColors.systemOrange.resolveFrom(context),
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
                const SizedBox(height: 4),
                Text(
                  user.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                if (user.remark.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    user.remark,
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
          const SizedBox(width: 8),
          if (busy)
            const CupertinoActivityIndicator(radius: 7)
          else
            StatusPill(
              label: user.active
                  ? l10n.baota_statusRunning
                  : l10n.baota_statusStopped,
              active: user.active,
            ),
        ],
      ),
    );
  }
}
