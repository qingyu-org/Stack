import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/api/baota/baota_docker_api.dart';
import '../../../../data/dto/baota/baota_dto.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/status_pill.dart';
import '../widgets/baota_state_views.dart';

/// 容器日志：按行数读取最近输出，支持关键字过滤与自动刷新。
class BaotaDockerLogsPage extends ConsumerStatefulWidget {
  const BaotaDockerLogsPage({
    super.key,
    required this.serverId,
    required this.container,
  });

  final int serverId;
  final BaotaDockerContainer container;

  @override
  ConsumerState<BaotaDockerLogsPage> createState() =>
      _BaotaDockerLogsPageState();
}

class _BaotaDockerLogsPageState extends ConsumerState<BaotaDockerLogsPage> {
  static const _tailOptions = [100, 300, 1000, 3000];

  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _timer;
  bool _pinnedToBottom = true;
  String _logs = '';
  int _tail = 300;
  String _search = '';
  bool _autoRefresh = true;
  bool _loading = true;
  bool _refreshing = false;
  Object? _error;

  String get _containerKey =>
      widget.container.id.isNotEmpty ? widget.container.id : widget.container.name;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _scrollController.addListener(() {
      if (!_scrollController.hasClients) return;
      final position = _scrollController.position;
      _pinnedToBottom =
          position.pixels >= position.maxScrollExtent - 40;
    });
    _load();
    _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _syncTimer() {
    _timer?.cancel();
    if (!_autoRefresh) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_refreshing) _load(silent: true);
    });
  }

  Future<void> _load({bool silent = false}) async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      if (!silent) {
        _loading = true;
        _error = null;
      }
    });
    try {
      final client = await ref.read(
        baotaClientProvider(widget.serverId).future,
      );
      final logs = await BaotaDockerApi(client).getContainerLogs(
        id: _containerKey,
        tail: _tail,
        search: _search,
      );
      if (!mounted) return;
      setState(() {
        _logs = logs;
        _loading = false;
        _error = null;
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // 自动刷新失败时保留上一次日志，只提示首次加载失败。
        if (!silent || _logs.isEmpty) _error = error;
      });
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _scrollToBottom() {
    if (!_pinnedToBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  void _applySearch() {
    final value = _searchController.text.trim();
    if (value == _search) return;
    setState(() => _search = value);
    _load();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _logs));
    if (!mounted) return;
    showAppSuccessToast(context.l10n.common_copiedToClipboard);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final container = widget.container;
    final running = container.isRunning;
    return FrostedScaffold(
      title: l10n.baota_containerLogs,
      trailingBuilder: (isDark, isOverlapping) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _logs.isEmpty ? null : _copy,
            child: const Icon(TablerIcons.copy, size: 19),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
            onPressed: _refreshing ? null : _load,
            child: _refreshing
                ? const CupertinoActivityIndicator(radius: 8)
                : const Icon(TablerIcons.refresh, size: 20),
          ),
        ],
      ),
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          FrostedScaffold.contentTopPadding(context) + 6,
          16,
          20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelListCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              margin: EdgeInsets.zero,
              child: Row(
                children: [
                  Icon(
                    TablerIcons.brand_docker,
                    size: 20,
                    color: CupertinoColors.activeBlue.resolveFrom(context),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          container.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.label(context),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          container.image,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.secondaryLabel(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPill(
                    label: running == true
                        ? l10n.baota_statusRunning
                        : running == false
                        ? l10n.baota_statusStopped
                        : l10n.common_unknown,
                    active: running,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            CupertinoTextField(
              controller: _searchController,
              placeholder: l10n.baota_dockerLogsSearchHint,
              prefix: Padding(
                padding: const EdgeInsets.only(left: 10, right: 6),
                child: Icon(
                  TablerIcons.search,
                  size: 16,
                  color: AppColors.tertiaryLabel(context),
                ),
              ),
              suffix: _searchController.text.isEmpty
                  ? null
                  : CupertinoButton(
                      padding: const EdgeInsets.only(right: 8),
                      minimumSize: Size.zero,
                      onPressed: () {
                        _searchController.clear();
                        _applySearch();
                      },
                      child: Icon(
                        TablerIcons.x,
                        size: 15,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _applySearch(),
              decoration: BoxDecoration(
                color: AppColors.tertiaryBackground(
                  context,
                ).withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  l10n.baota_dockerLogsLines,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        for (final option in _tailOptions) ...[
                          _TailChip(
                            label: '$option',
                            selected: option == _tail,
                            onTap: () {
                              if (_tail == option) return;
                              setState(() => _tail = option);
                              _load();
                            },
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  l10n.baota_dockerLogsAutoShort,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
                const SizedBox(width: 2),
                Transform.scale(
                  scale: 0.82,
                  child: CupertinoSwitch(
                    value: _autoRefresh,
                    activeTrackColor: CupertinoColors.activeBlue.resolveFrom(
                      context,
                    ),
                    onChanged: (value) {
                      setState(() => _autoRefresh = value);
                      _syncTimer();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(child: _buildLogs()),
          ],
        ),
      ),
    );
  }

  Widget _buildLogs() {
    if (_loading) return const BaotaLoadingView();
    if (_error != null && _logs.isEmpty) {
      return BaotaErrorView(error: _error!, onRetry: _load);
    }
    final l10n = context.l10n;
    final text = _logs.trimRight();
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.separator(context).withValues(alpha: 0.18),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: text.isEmpty
          ? Center(
              child: Text(
                l10n.baota_dockerLogsEmpty,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF8E8E93),
                ),
              ),
            )
          : SingleChildScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              child: Text(
                text,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  height: 1.55,
                  color: Color(0xFFE5E5EA),
                ),
              ),
            ),
    );
  }
}

class _TailChip extends StatelessWidget {
  const _TailChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoColors.activeBlue.resolveFrom(context);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.14)
              : AppColors.tertiaryBackground(context).withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.5)
                : CupertinoColors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? accent : AppColors.secondaryLabel(context),
          ),
        ),
      ),
    );
  }
}
