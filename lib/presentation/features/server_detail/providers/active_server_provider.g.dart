// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'active_server_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$activeServerIdHash() => r'3ffa34446a918e7ec9f5039d9a28529d3a5f55b1';

/// 当前激活服务器的 id。
///
/// 在 `ServerDetailPage` 入口通过 `ProviderScope.overrides` 注入，
/// 子树内任意 Tab / Provider 可 `ref.watch(activeServerIdProvider)` 获取。
///
/// Copied from [activeServerId].
@ProviderFor(activeServerId)
final activeServerIdProvider = Provider<int>.internal(
  activeServerId,
  name: r'activeServerIdProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$activeServerIdHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef ActiveServerIdRef = ProviderRef<int>;
String _$activeServerHash() => r'7fc25c0e86a9904f18ba041fe80c5a4301c1eb33';

/// 当前激活服务器的完整配置（面板类型、版本、授权）。
///
/// Copied from [activeServer].
@ProviderFor(activeServer)
final activeServerProvider = AutoDisposeFutureProvider<Server?>.internal(
  activeServer,
  name: r'activeServerProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$activeServerHash,
  dependencies: <ProviderOrFamily>[activeServerIdProvider],
  allTransitiveDependencies: <ProviderOrFamily>{
    activeServerIdProvider,
    ...?activeServerIdProvider.allTransitiveDependencies,
  },
);

typedef ActiveServerRef = AutoDisposeFutureProviderRef<Server?>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member
