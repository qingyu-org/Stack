import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/baota_client_provider.dart';
import '../../../../data/api/baota/baota_plugin_api.dart';
import '../../../../data/dto/baota/baota_plugin_dto.dart';
import '../plugins/baota_plugin_specs.dart';

class BaotaPluginCatalogEntry {
  const BaotaPluginCatalogEntry({required this.spec, this.info, this.error});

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

/// 已适配插件的安装/版本状态。
///
/// 每个插件独立探测；单个插件失败不会让整个插件中心变成错误页。结果按
/// “已安装在前”排序，未安装的保持规格表顺序。
final baotaPluginCatalogProvider = FutureProvider.autoDispose
    .family<BaotaPluginCatalog, int>((ref, serverId) async {
      final client = await ref.watch(baotaClientProvider(serverId).future);
      final api = BaotaPluginApi(client);
      final entries = await Future.wait(
        baotaPluginSpecs.map((spec) async {
          // 候选内部名按顺序试，第一个探测到的就用它。
          for (final name in spec.candidates) {
            try {
              final found = await api.find(name);
              if (found != null) {
                return BaotaPluginCatalogEntry(spec: spec, info: found);
              }
            } catch (error) {
              return BaotaPluginCatalogEntry(spec: spec, error: error);
            }
          }
          return BaotaPluginCatalogEntry(spec: spec);
        }),
      );
      entries.sort((a, b) {
        // 已安装的排在前面；其余保持规格表里的顺序。
        final left = a.info?.installed == true ? 0 : 1;
        final right = b.info?.installed == true ? 0 : 1;
        if (left != right) return left.compareTo(right);
        return baotaPluginSpecs
            .indexOf(a.spec)
            .compareTo(baotaPluginSpecs.indexOf(b.spec));
      });
      return BaotaPluginCatalog(entries);
    });
