import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:featherstack/core/widgets/app_toggle_switch.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/container/container_by_image_dto.dart';
import '../../../../data/dto/container/container_search_dto.dart';
import '../../../../data/repositories_impl/container_repository_impl.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/frosted_dialog.dart';

/// 容器镜像升级对话框。
///
/// 默认使用「普通更新」：复用服务器上已有的镜像，只有用户显式打开
/// 「强制拉取」时才会向远端仓库重新拉取同一 tag。执行前会尝试预览使用
/// 目标镜像的容器；预览失败只降级为提示，不阻塞正常升级流程。
class ContainerUpgradeDialog extends ConsumerStatefulWidget {
  const ContainerUpgradeDialog({super.key, required this.container});

  final ContainerItemDto container;

  @override
  ConsumerState<ContainerUpgradeDialog> createState() =>
      _ContainerUpgradeDialogState();
}

class _ContainerUpgradeDialogState
    extends ConsumerState<ContainerUpgradeDialog> {
  late final TextEditingController _imageController;
  Timer? _previewDebounce;
  List<ContainerByImageDto>? _preview;
  Object? _previewError;
  bool _previewLoading = false;
  int _previewGeneration = 0;
  bool _forcePull = false;
  bool _submitting = false;

  String get _currentImage => widget.container.imageName.trim();

  @override
  void initState() {
    super.initState();
    _imageController = TextEditingController(text: _currentImage);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPreview());
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    _imageController.dispose();
    super.dispose();
  }

  void _onImageChanged(String _) {
    setState(() {});
    _previewDebounce?.cancel();
    _previewDebounce = Timer(const Duration(milliseconds: 350), _loadPreview);
  }

  Future<void> _loadPreview() async {
    final image = _imageController.text.trim();
    if (image.isEmpty) {
      setState(() {
        _preview = null;
        _previewError = null;
        _previewLoading = false;
      });
      return;
    }

    final generation = ++_previewGeneration;
    setState(() {
      _previewLoading = true;
      _previewError = null;
    });

    try {
      final repo = await ref.read(containerRepositoryProvider.future);
      final containers = await repo.getContainersByImage(image);
      if (!mounted || generation != _previewGeneration) return;
      setState(() {
        _preview = containers;
        _previewLoading = false;
      });
    } catch (error) {
      if (!mounted || generation != _previewGeneration) return;
      setState(() {
        _preview = null;
        _previewError = error;
        _previewLoading = false;
      });
    }
  }

  void _useCurrentImage() {
    _imageController.text = _currentImage;
    _onImageChanged(_currentImage);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final image = _imageController.text.trim();
    if (image.isEmpty) {
      showAppErrorToast(context.l10n.containers_targetImageRequired);
      return;
    }

    setState(() => _submitting = true);
    final taskID = const Uuid().v4();

    try {
      final repo = await ref.read(containerRepositoryProvider.future);
      await repo.upgradeContainer(
        taskID: taskID,
        names: [widget.container.name],
        image: image,
        forcePull: _forcePull,
      );

      if (mounted) {
        Navigator.of(context).pop(taskID);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        showAppErrorToast(
          context.l10n.containers_submitUpgradeFailed,
          description: e.toString(),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final targetImage = _imageController.text.trim();
    final usesCurrentImage = targetImage == _currentImage;

    return FrostedDialog(
      title: l10n.containers_upgradeContainer,
      icon: TablerIcons.package_export,
      onCancel: _submitting ? null : () => Navigator.of(context).pop(),
      onConfirm: _submitting ? null : _submit,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InfoRow(
            label: l10n.containers_currentImage,
            value: _currentImage.isEmpty ? l10n.baota_unknown : _currentImage,
          ),
          const SizedBox(height: 12),
          Text(
            l10n.containers_targetImage,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          CupertinoTextField(
            key: const ValueKey('container-upgrade-image-field'),
            controller: _imageController,
            placeholder: l10n.containers_tagPlaceholder,
            autofocus: false,
            enabled: !_submitting,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: _onImageChanged,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.tertiaryBackground(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.separator(context),
                width: 0.5,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.containers_targetImageHint,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
              ),
              if (!usesCurrentImage && !_submitting)
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  onPressed: _useCurrentImage,
                  child: Text(
                    l10n.containers_keepCurrentImage,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _buildPreview(context),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.containers_forcePullImage,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      l10n.containers_forcePullImageSubtitle,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: AppColors.secondaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AppToggleSwitch(
                key: const ValueKey('container-upgrade-force-pull'),
                value: _forcePull,
                onChanged: _submitting
                    ? null
                    : (v) => setState(() => _forcePull = v),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Notice(
            icon: TablerIcons.info_circle,
            color: CupertinoColors.systemBlue,
            text: _forcePull
                ? l10n.containers_forcePullWarning
                : l10n.containers_normalUpdateHint,
          ),
          const SizedBox(height: 10),
          _Notice(
            icon: TablerIcons.alert_triangle,
            color: CupertinoColors.systemOrange,
            text: l10n.containers_upgradeDataLossWarning,
          ),
          if (_submitting) ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CupertinoActivityIndicator(),
                const SizedBox(width: 8),
                Text(
                  l10n.containers_upgradeInProgress,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final l10n = context.l10n;
    if (_previewLoading) {
      return Row(
        children: [
          const CupertinoActivityIndicator(radius: 6),
          const SizedBox(width: 8),
          Text(
            l10n.containers_imagePreviewLoading,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ],
      );
    }

    if (_previewError != null) {
      return Text(
        l10n.containers_imagePreviewUnavailable,
        style: TextStyle(fontSize: 11, color: AppColors.tertiaryLabel(context)),
      );
    }

    final preview = _preview;
    if (preview == null) return const SizedBox.shrink();

    return Text(
      l10n.containers_imagePreviewAffected(preview.length),
      style: TextStyle(fontSize: 11, color: AppColors.secondaryLabel(context)),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: AppColors.secondaryLabel(context),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.label(context),
            ),
          ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: CupertinoDynamicColor.resolve(color, context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
