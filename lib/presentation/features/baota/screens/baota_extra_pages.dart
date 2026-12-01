import 'package:flutter/cupertino.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../tabs/baota_containers_tab.dart';
import '../tabs/baota_cron_tab.dart';
import '../tabs/baota_databases_tab.dart';

/// 宝塔数据库页：复用 beta.2 的数据库标签页，挂到新的宝塔导航里。
class BaotaDatabasesPage extends StatelessWidget {
  const BaotaDatabasesPage({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context) {
    return FrostedScaffold(
      title: context.l10n.baota_tabDatabases,
      body: BaotaDatabasesTab(serverId: serverId),
    );
  }
}

/// 宝塔容器页：复用 beta.2 的容器标签页。
class BaotaContainersPage extends StatelessWidget {
  const BaotaContainersPage({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context) {
    return FrostedScaffold(
      title: context.l10n.baota_tabContainers,
      body: BaotaContainersTab(serverId: serverId),
    );
  }
}

/// 宝塔计划任务页：复用 beta.2 的计划任务标签页。
class BaotaCronPage extends StatelessWidget {
  const BaotaCronPage({super.key, required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context) {
    return FrostedScaffold(
      title: context.l10n.baota_tabCron,
      body: BaotaCronTab(serverId: serverId),
    );
  }
}
