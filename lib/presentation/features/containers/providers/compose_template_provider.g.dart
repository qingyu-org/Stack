// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'compose_template_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$composeTemplateControllerHash() =>
    r'af86400890c51cae60541a9d299c2fc2676a3b93';

/// See also [ComposeTemplateController].
@ProviderFor(ComposeTemplateController)
final composeTemplateControllerProvider =
    AutoDisposeAsyncNotifierProvider<
      ComposeTemplateController,
      ComposeTemplateState
    >.internal(
      ComposeTemplateController.new,
      name: r'composeTemplateControllerProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$composeTemplateControllerHash,
      dependencies: <ProviderOrFamily>[containerRepositoryProvider],
      allTransitiveDependencies: <ProviderOrFamily>{
        containerRepositoryProvider,
        ...?containerRepositoryProvider.allTransitiveDependencies,
      },
    );

typedef _$ComposeTemplateController =
    AutoDisposeAsyncNotifier<ComposeTemplateState>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member
