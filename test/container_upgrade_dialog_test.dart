import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toastification/toastification.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/core/widgets/app_toggle_switch.dart';
import 'package:featherstack/data/dto/container/container_by_image_dto.dart';
import 'package:featherstack/data/dto/container/container_search_dto.dart';
import 'package:featherstack/data/repositories_impl/container_repository_impl.dart';
import 'package:featherstack/domain/repositories/container_repository.dart';
import 'package:featherstack/presentation/features/containers/widgets/container_upgrade_dialog.dart';

class _FakeContainerRepository implements ContainerRepository {
  _FakeContainerRepository({
    this.preview = const [],
    this.previewError,
    this.submitError,
    this.submitCompleter,
  });

  final List<ContainerByImageDto> preview;
  final Object? previewError;
  final Object? submitError;
  final Completer<void>? submitCompleter;

  int previewCalls = 0;
  int upgradeCalls = 0;
  String? submittedImage;
  bool? submittedForcePull;
  List<String>? submittedNames;

  @override
  Future<List<ContainerByImageDto>> getContainersByImage(
    String imageName,
  ) async {
    previewCalls++;
    if (previewError != null) throw previewError!;
    return preview;
  }

  @override
  Future<void> upgradeContainer({
    required String taskID,
    required List<String> names,
    required String image,
    required bool forcePull,
  }) async {
    upgradeCalls++;
    submittedImage = image;
    submittedForcePull = forcePull;
    submittedNames = names;
    if (submitError != null) throw submitError!;
    if (submitCompleter != null) await submitCompleter!.future;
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

Widget _host(_FakeContainerRepository repo) {
  return ProviderScope(
    overrides: [containerRepositoryProvider.overrideWith((ref) async => repo)],
    child: const ToastificationWrapper(
      child: PerformanceModeScope(
        enabled: true,
        child: CupertinoApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ContainerUpgradeDialog(container: _container),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('normal update defaults force pull off and submits once', (
    tester,
  ) async {
    final repo = _FakeContainerRepository();
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    final toggle = tester.widget<AppToggleSwitch>(
      find.byKey(const ValueKey('container-upgrade-force-pull')),
    );
    expect(toggle.value, isFalse);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(repo.upgradeCalls, 1);
    expect(repo.submittedImage, 'nginx:latest');
    expect(repo.submittedForcePull, isFalse);
    expect(repo.submittedNames, ['web']);
  });

  testWidgets('empty target image cannot be submitted', (tester) async {
    final repo = _FakeContainerRepository();
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('container-upgrade-image-field')),
      '   ',
    );
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));

    expect(repo.upgradeCalls, 0);
  });

  testWidgets('turning on force pull swaps the normal hint for the warning', (
    tester,
  ) async {
    final repo = _FakeContainerRepository();
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Normal update reuses the image already on the server. '
        'It may not include upstream changes.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Force pull fetches the tag again'),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('container-upgrade-force-pull')),
    );
    await tester.pump();

    expect(
      find.text(
        'Force pull fetches the tag again and may change the image digest. '
        'The container is rebuilt and briefly unavailable.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Normal update reuses the image'), findsNothing);
  });

  testWidgets('force pull is sent only after explicitly enabling it', (
    tester,
  ) async {
    final repo = _FakeContainerRepository();
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('container-upgrade-force-pull')),
    );
    await tester.pump();
    final toggle = tester.widget<AppToggleSwitch>(
      find.byKey(const ValueKey('container-upgrade-force-pull')),
    );
    expect(toggle.value, isTrue);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(repo.upgradeCalls, 1);
    expect(repo.submittedForcePull, isTrue);
  });

  testWidgets('a second confirm tap while submitting is ignored', (
    tester,
  ) async {
    final completer = Completer<void>();
    final repo = _FakeContainerRepository(submitCompleter: completer);
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm'));
    await tester.pump();
    await tester.tap(find.text('Confirm'));
    await tester.pump();

    expect(repo.upgradeCalls, 1);

    completer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('preview reports how many containers use the image', (
    tester,
  ) async {
    final repo = _FakeContainerRepository(
      preview: const [
        ContainerByImageDto(name: 'web', state: 'running'),
        ContainerByImageDto(name: 'worker', state: 'running'),
      ],
    );
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    expect(repo.previewCalls, greaterThanOrEqualTo(1));
    expect(find.text('2 containers use this image'), findsOneWidget);
  });

  testWidgets('preview failure does not block the upgrade', (tester) async {
    final repo = _FakeContainerRepository(
      previewError: StateError('preview unavailable'),
    );
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Unable to preview affected containers. The upgrade can still continue.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(repo.upgradeCalls, 1);
  });

  testWidgets('API failure keeps the dialog open and preserves input', (
    tester,
  ) async {
    final repo = _FakeContainerRepository(
      submitError: StateError('upgrade rejected'),
    );
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('container-upgrade-image-field')),
      'nginx:1.28',
    );
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));

    expect(repo.upgradeCalls, 1);
    expect(find.text('nginx:1.28'), findsOneWidget);
    expect(find.text('Confirm'), findsOneWidget);
    expect(repo.submittedImage, 'nginx:1.28');
  });

  testWidgets('restoring the current image uses the same tag again', (
    tester,
  ) async {
    final repo = _FakeContainerRepository();
    await tester.pumpWidget(_host(repo));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('container-upgrade-image-field')),
      'nginx:1.28',
    );
    await tester.pump();
    await tester.tap(find.text('Use Current'));
    await tester.pump();

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(repo.submittedImage, 'nginx:latest');
  });
}
