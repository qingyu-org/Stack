import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/network/network_exceptions.dart';
import 'package:featherstack/data/dto/website/website_dto.dart';
import 'package:featherstack/domain/entities/panel_type.dart';
import 'package:featherstack/domain/entities/server.dart';
import 'package:featherstack/presentation/features/server_detail/providers/active_server_provider.dart';
import 'package:featherstack/presentation/features/servers/providers/servers_provider.dart';
import 'package:featherstack/presentation/features/websites/models/websites_view_state.dart';
import 'package:featherstack/presentation/features/websites/providers/websites_provider.dart';
import 'package:featherstack/presentation/features/websites/screens/websites_page.dart';
import 'package:featherstack/presentation/features/websites/widgets/website_list_item.dart';

/// 网站页的状态与交互测试。
///
/// 覆盖 AC-10：宝塔/1Panel 加载失败时展示带面板名的结构化原因、错误详情
/// 和重试按钮；重试成功后列表恢复；空列表与状态筛选可操作。
void main() {
  Server _server(PanelType panelType) {
    final server = Server()
      ..id = 1
      ..host = '127.0.0.1'
      ..port = 8888
      ..panelType = panelType;
    server.name = '演示服务器';
    return server;
  }

  WebsiteDto _site(int id, String domain, String status) {
    return WebsiteDto(
      id: id,
      primaryDomain: domain,
      status: status,
      type: 'static',
      protocol: 'http',
      expireDate: '',
      sslExpireDate: '',
      remark: '',
      createdAt: '',
      updatedAt: '',
      siteDir: '',
      sitePath: '',
      runtimeName: '静态',
      websiteRuntimeType: 'static',
      dbID: 0,
      dbType: '',
    );
  }

  Widget _app(List<Override> overrides) {
    return ProviderScope(
      overrides: overrides,
      child: CupertinoApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const CupertinoPageScaffold(child: WebsitesPage()),
      ),
    );
  }

  List<Override> _overrides({
    required PanelType panelType,
    required _FakeWebsitesController controller,
  }) {
    return [
      activeServerIdProvider.overrideWithValue(1),
      serversNotifierProvider.overrideWith(
        () => _FakeServersNotifier([_server(panelType)]),
      ),
      websitesControllerProvider.overrideWith(() => controller),
    ];
  }

  testWidgets('baota load failure shows panel name, reason and retry', (
    tester,
  ) async {
    final controller = _FakeWebsitesController(
      initial: AsyncValue.error(
        const HttpException('宝塔站点接口返回 404：站点接口不可用', statusCode: 404),
        StackTrace.empty,
      ),
      afterRefresh: WebsitesViewState(
        websites: [_site(1, 'recovered.example.com', 'Running')],
      ),
    );

    await tester.pumpWidget(
      _app(_overrides(panelType: PanelType.baota, controller: controller)),
    );
    await tester.pump();

    expect(find.text('无法加载宝塔面板网站数据'), findsOneWidget);
    expect(find.textContaining('站点接口不可用'), findsOneWidget);
    expect(find.textContaining('404'), findsWidgets);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();

    expect(controller.refreshCalls, 1);
    expect(find.byKey(const ValueKey('website-1')), findsOneWidget);
    expect(find.text('无法加载宝塔面板网站数据'), findsNothing);

    await _dispose(tester);
  });

  testWidgets('1Panel load failure uses the 1Panel panel name', (tester) async {
    final controller = _FakeWebsitesController(
      initial: AsyncValue.error(
        const NetworkConnectionException('无法连接 1Panel'),
        StackTrace.empty,
      ),
    );

    await tester.pumpWidget(
      _app(_overrides(panelType: PanelType.onePanel, controller: controller)),
    );
    await tester.pump();

    expect(find.text('无法加载1Panel网站数据'), findsOneWidget);
    expect(find.textContaining('无法连接 1Panel'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await _dispose(tester);
  });

  testWidgets('empty website list shows the empty state', (tester) async {
    final controller = _FakeWebsitesController(
      initial: const AsyncValue.data(WebsitesViewState()),
    );

    await tester.pumpWidget(
      _app(_overrides(panelType: PanelType.baota, controller: controller)),
    );
    await tester.pump();

    expect(find.text('暂无网站'), findsOneWidget);
    expect(find.byType(WebsiteListItem), findsNothing);

    await _dispose(tester);
  });

  testWidgets('running and stopped filters narrow the list', (tester) async {
    final controller = _FakeWebsitesController(
      initial: AsyncValue.data(
        WebsitesViewState(
          websites: [
            _site(1, 'running-one.example.com', 'Running'),
            _site(2, 'running-two.example.com', 'Running'),
            _site(3, 'stopped.example.com', 'Stopped'),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      _app(_overrides(panelType: PanelType.baota, controller: controller)),
    );
    await tester.pump();

    expect(find.text('running-one.example.com'), findsOneWidget);
    expect(find.text('running-two.example.com'), findsOneWidget);
    expect(find.text('stopped.example.com'), findsOneWidget);

    await tester.tap(find.text('已停止').first);
    await tester.pump();

    expect(find.text('running-one.example.com'), findsNothing);
    expect(find.text('running-two.example.com'), findsNothing);
    expect(find.text('stopped.example.com'), findsOneWidget);

    await tester.tap(find.text('运行中').first);
    await tester.pump();

    expect(find.text('running-one.example.com'), findsOneWidget);
    expect(find.text('stopped.example.com'), findsNothing);

    await _dispose(tester);
  });
}

/// 卸载页面并推进一帧，让骨架屏动画的零延时计时器结算，
/// 避免测试结束时报 “Pending timers”。
Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

class _FakeServersNotifier extends ServersNotifier {
  _FakeServersNotifier(this.servers);

  final List<Server> servers;

  @override
  Future<List<Server>> build() async => servers;
}

class _FakeWebsitesController extends WebsitesController {
  _FakeWebsitesController({required this.initial, this.afterRefresh});

  final AsyncValue<WebsitesViewState> initial;
  final WebsitesViewState? afterRefresh;
  int refreshCalls = 0;

  @override
  Future<WebsitesViewState> build() {
    return initial.when(
      data: (state) async => state,
      error: (error, stack) => Future<WebsitesViewState>.error(error, stack),
      loading: () => Completer<WebsitesViewState>().future,
    );
  }

  @override
  Future<void> refresh() async {
    refreshCalls++;
    final next = afterRefresh;
    if (next != null) state = AsyncData(next);
  }
}
