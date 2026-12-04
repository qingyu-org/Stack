import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/data/dto/common/page_result.dart';
import 'package:featherstack/data/dto/common/task_log_dto.dart';
import 'package:featherstack/data/dto/container/container_by_image_dto.dart';
import 'package:featherstack/data/dto/container/container_search_dto.dart';
import 'package:featherstack/data/dto/container/container_status_dto.dart';
import 'package:featherstack/data/dto/container/container_resource_stats_dto.dart';
import 'package:featherstack/data/dto/container/image_dtos.dart';
import 'package:featherstack/data/repositories_impl/container_repository_impl.dart';
import 'package:featherstack/domain/repositories/container_repository.dart';
import 'package:featherstack/presentation/common/components/task_log_sheet.dart';
import 'package:featherstack/presentation/features/containers/providers/container_list_provider.dart';
import 'package:featherstack/presentation/features/containers/providers/image_list_provider.dart';
import 'package:featherstack/presentation/features/containers/widgets/container_action_sheet.dart';
import 'package:featherstack/presentation/features/containers/widgets/container_upgrade_dialog.dart';
import 'package:featherstack/presentation/features/server_detail/providers/active_server_provider.dart';
import 'package:toastification/toastification.dart';

class _FlowRepository implements ContainerRepository {
  int searchCalls = 0;
  int imageSearchCalls = 0;
  int upgradeCalls = 0;

  @override
  Future<ContainerStatusDto> getStatus() async => const ContainerStatusDto(
    created: 0,
    running: 1,
    paused: 0,
    restarting: 0,
    removing: 0,
    exited: 0,
    dead: 0,
    containerCount: 1,
    composeCount: 0,
    composeTemplateCount: 0,
    imageCount: 1,
    networkCount: 0,
    volumeCount: 0,
    repoCount: 0,
  );

  @override
  Future<ContainerSearchDto> searchContainers({
    String state = 'all',
    int page = 1,
    int pageSize = 20,
    String filters = '',
    String orderBy = 'createdAt',
    String order = 'null',
    bool excludeAppStore = false,
    String name = '',
  }) async {
    searchCalls++;
    return const ContainerSearchDto(total: 1, items: [_container]);
  }

  @override
  Future<List<ContainerResourceStatsDto>> getContainerResourceStats() async =>
      const [];

  @override
  Future<List<ContainerByImageDto>> getContainersByImage(
    String imageName,
  ) async => const [ContainerByImageDto(name: 'web', state: 'running')];

  @override
  Future<PageResult<DockerImageInfo>> searchImages(PageImageReq req) async {
    imageSearchCalls++;
    return const PageResult(total: 0, items: []);
  }

  @override
  Future<void> upgradeContainer({
    required String taskID,
    required List<String> names,
    required String image,
    required bool forcePull,
  }) async {
    upgradeCalls++;
  }

  @override
  Future<TaskLogDto> readTaskLog(String taskID) async {
    throw StateError('log unavailable');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _container = ContainerItemDto(
  containerID: 'id-1',
  name: 'web',
  imageID: 'sha256:1',
  imageName: 'nginx:latest',
  createTime: '2026-01-01',
  state: 'running',
  runTime: '1 day',
  isFromApp: false,
  isFromCompose: false,
  isPinned: false,
  description: '',
);

Widget _wrap(Widget child, {List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: overrides,
    child: ToastificationWrapper(
      child: PerformanceModeScope(
        enabled: true,
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        ),
      ),
    ),
  );
}

Future<void> _waitForLoad(ProviderContainer container) async {
  container.read(containerListControllerProvider);
  for (var i = 0; i < 60; i++) {
    if (!container.read(containerListControllerProvider).isLoading) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test('task completion refresh reloads the container list', () async {
    final repo = _FlowRepository();
    final container = ProviderContainer(
      overrides: [
        activeServerIdProvider.overrideWithValue(1),
        containerRepositoryProvider.overrideWith((ref) async => repo),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      containerListControllerProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);

    await _waitForLoad(container);
    final before = repo.searchCalls;
    expect(before, greaterThan(0));

    refreshContainerListsAfterUpgrade(container);
    await _waitForLoad(container);

    expect(repo.searchCalls, greaterThan(before));
  });

  test('task completion refresh also reloads the image list', () async {
    final repo = _FlowRepository();
    final container = ProviderContainer(
      overrides: [
        activeServerIdProvider.overrideWithValue(1),
        containerRepositoryProvider.overrideWith((ref) async => repo),
      ],
    );
    addTearDown(container.dispose);
    final containerSub = container.listen(
      containerListControllerProvider,
      (_, _) {},
    );
    final imageSub = container.listen(imageListControllerProvider, (_, _) {});
    addTearDown(containerSub.close);
    addTearDown(imageSub.close);

    await _waitForLoad(container);
    for (var i = 0; i < 60 && repo.imageSearchCalls == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final before = repo.imageSearchCalls;
    expect(before, greaterThan(0));

    refreshContainerListsAfterUpgrade(container);
    for (var i = 0; i < 60 && repo.imageSearchCalls == before; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect(repo.imageSearchCalls, greaterThan(before));
  });

  testWidgets('dialog returns the queued task id', (tester) async {
    final repo = _FlowRepository();
    String? result;
    await tester.pumpWidget(
      _wrap(
        CupertinoPageScaffold(
          child: Center(
            child: CupertinoButton(
              onPressed: () async {
                result = await showCupertinoDialog<String>(
                  context: tester.element(find.byType(CupertinoButton).first),
                  builder: (_) =>
                      const ContainerUpgradeDialog(container: _container),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
        overrides: [
          containerRepositoryProvider.overrideWith((ref) async => repo),
        ],
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(repo.upgradeCalls, 1);
    expect(result, isNotNull);
    expect(result, isNotEmpty);
  });

  testWidgets('successful task log shows its status and output', (
    tester,
  ) async {
    final log = const TaskLogDto(
      end: true,
      path: '/var/log/task.log',
      total: 1,
      taskStatus: 'Success',
      lines: ['container recreated'],
      scope: 'container',
      totalLines: 1,
    );
    await tester.pumpWidget(
      _wrap(
        CupertinoPageScaffold(
          child: Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                onPressed: () => showTaskLogSheet(
                  context,
                  title: 'Upgrade container: web',
                  taskID: 'task-1',
                  reader: (_) async => log,
                ),
                child: const Text('show-log'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show-log'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Success'), findsOneWidget);
    expect(find.text('container recreated'), findsOneWidget);
  });

  testWidgets('failed task log shows the failure and task output', (
    tester,
  ) async {
    final log = const TaskLogDto(
      end: true,
      path: '/var/log/task.log',
      total: 1,
      taskStatus: 'Failed',
      lines: ['pull access denied'],
      scope: 'container',
      totalLines: 1,
    );
    await tester.pumpWidget(
      _wrap(
        CupertinoPageScaffold(
          child: Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                onPressed: () => showTaskLogSheet(
                  context,
                  title: 'Upgrade container: web',
                  taskID: 'task-2',
                  reader: (_) async => log,
                ),
                child: const Text('show-log'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show-log'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Failed'), findsOneWidget);
    expect(find.text('pull access denied'), findsOneWidget);
  });

  testWidgets('reader failure is surfaced instead of a false success', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        CupertinoPageScaffold(
          child: Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                onPressed: () => showTaskLogSheet(
                  context,
                  title: 'Upgrade container: web',
                  taskID: 'task-3',
                  reader: (_) async => throw StateError('log unavailable'),
                ),
                child: const Text('show-log'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show-log'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Failed to read task logs'), findsOneWidget);
    expect(find.textContaining('log unavailable'), findsOneWidget);
  });

  testWidgets('a finished task log notifies completion exactly once', (
    tester,
  ) async {
    var finished = 0;
    const log = TaskLogDto(
      end: true,
      path: '/var/log/task.log',
      total: 1,
      taskStatus: 'Success',
      lines: ['container recreated'],
      scope: 'container',
      totalLines: 1,
    );
    await tester.pumpWidget(
      _wrap(
        CupertinoPageScaffold(
          child: Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                onPressed: () => showTaskLogSheet(
                  context,
                  title: 'Upgrade container: web',
                  taskID: 'task-4',
                  reader: (_) async => log,
                  onFinished: () => finished++,
                ),
                child: const Text('show-log'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show-log'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));

    expect(finished, 1);
  });

  testWidgets('a failed log read does not report task completion', (
    tester,
  ) async {
    var finished = 0;
    await tester.pumpWidget(
      _wrap(
        CupertinoPageScaffold(
          child: Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                onPressed: () => showTaskLogSheet(
                  context,
                  title: 'Upgrade container: web',
                  taskID: 'task-5',
                  reader: (_) async => throw StateError('log unavailable'),
                  onFinished: () => finished++,
                ),
                child: const Text('show-log'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show-log'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));

    expect(finished, 0);
    expect(find.text('Failed to read task logs'), findsOneWidget);
  });
}
