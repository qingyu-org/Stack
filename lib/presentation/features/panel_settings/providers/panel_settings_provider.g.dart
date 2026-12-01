// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'panel_settings_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$panelSettingsControllerHash() =>
    r'a5342e62c1f9e833e4462ab9d3db2a9da05837c1';

/// See also [PanelSettingsController].
@ProviderFor(PanelSettingsController)
final panelSettingsControllerProvider = AutoDisposeAsyncNotifierProvider<
    PanelSettingsController, PanelSettingsViewState>.internal(
  PanelSettingsController.new,
  name: r'panelSettingsControllerProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$panelSettingsControllerHash,
  dependencies: <ProviderOrFamily>[
    settingRepositoryProvider,
    activeServerIdProvider
  ],
  allTransitiveDependencies: <ProviderOrFamily>{
    settingRepositoryProvider,
    ...?settingRepositoryProvider.allTransitiveDependencies,
    activeServerIdProvider,
    ...?activeServerIdProvider.allTransitiveDependencies
  },
);

typedef _$PanelSettingsController
    = AutoDisposeAsyncNotifier<PanelSettingsViewState>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member
