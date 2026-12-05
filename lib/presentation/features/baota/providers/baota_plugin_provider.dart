import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/baota_client_provider.dart';
import '../../../../data/api/baota/baota_plugin_api.dart';
import '../../../../data/dto/baota/baota_plugin_dto.dart';
import '../plugins/baota_plugin_specs.dart';

class BaotaPluginCatalogEntry {
  const BaotaPluginCatalogEntry({
    required this.spec,
    this.info,
    this.error,
  });

  final BaotaPluginSpec spec;
  final BaotaPluginInfo? info;
  final Object? error;
}

class BaotaPluginCatalog {
  const BaotaPluginCatalog(this.entries);

  final List<BaotaPluginCatalogEntry> entries;

  int get installedCount =>
      entries.where((entry) => entry.info?.installed ?? false).length;
}

/// 五个目标插件的安装/版本状态。
///
/// 每个插件独立探测；单个插件失败不会让整个插件中心变成错误页。
final baotaPluginCatalogProvider = FutureProvider.autoDispose
    .family<BaotaPluginCatalog, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      final api = BaotaPluginApi(client);
      final entries = await Future.wait(
        baotaPluginSpecs.map((spec) async {
          Object? lastError;
          for (final name in spec.candidates) {
            try {
              final info = await api.find(name);
              if (info != null) {
                return BaotaPluginCatalogEntry(spec: spec, info: info);
              }
            } catch (error) {
              lastError = error;
            }
          }
          return BaotaPluginCatalogEntry(spec: spec, error: lastError);
        }),
      );
      return BaotaPluginCatalog(entries);
    });
