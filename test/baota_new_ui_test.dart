import 'dart:math' as math;

import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/core/network/network_exceptions.dart';
import 'package:featherstack/core/network/baota_client_provider.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_compose_deploy_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_compose_templates_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_database_status_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_docker_detail_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_docker_logs_page.dart';
import 'package:featherstack/presentation/features/baota/screens/baota_tools_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toastification/toastification.dart';

Widget _app(
  Widget child, {
  required List<Override> overrides,
  Locale locale = const Locale('zh'),
}) {
  return ProviderScope(
    overrides: overrides,
    child: ToastificationWrapper(
      child: PerformanceModeScope(
        enabled: true,
        child: CupertinoApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        ),
      ),
    ),
  );
}

Widget _host(
  Widget child, {
  required BaotaClient client,
  Locale locale = const Locale('zh'),
}) {
  return _app(
    child,
    overrides: [baotaClientProvider.overrideWith((ref, id) async => client)],
    locale: locale,
  );
}

/// 真实 HTTP 需要在 runAsync 内推进，否则页面永远停在加载骨架。
Future<void> _pumpPage(
  WidgetTester tester,
  Widget page, {
  required BaotaClient client,
  Locale locale = const Locale('zh'),
}) async {
  // 假客户端不走真实网络，依赖在假时间里就能完成，不需要 runAsync。
  await tester.pumpWidget(_host(page, client: client, locale: locale));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump();
}

void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

void main() {
  late _FakePanelClient client;
  late bool taskLogsFail;
  late bool httpsUnavailable;
  late bool httpsPartial;
  late int detailActive;
  late int detailMaxActive;

  setUp(() async {
    taskLogsFail = false;
    httpsUnavailable = false;
    httpsPartial = false;
    detailActive = 0;
    detailMaxActive = 0;
    client = _FakePanelClient(
      state: () => (
        taskLogsFail: taskLogsFail,
        httpsUnavailable: httpsUnavailable,
        httpsPartial: httpsPartial,
      ),
      onDetailStart: () {
        detailActive++;
        detailMaxActive = math.max(detailMaxActive, detailActive);
      },
      onDetailEnd: () {
        detailActive--;
      },
    );
  });

  tearDown(() async {
    client.dispose();
  });

  const container = BaotaDockerContainer(
    id: '0123456789abcdef',
    name: 'demo-app',
    image: 'nginx:latest',
    state: 'running',
    status: 'Up 2 hours',
  );

  testWidgets('container logs and detail render on a narrow screen', (
    tester,
  ) async {
    _size(tester, const Size(320, 640));

    await _pumpPage(
      tester,
      BaotaDockerLogsPage(serverId: 7, container: container),
      client: client,
    );
    expect(find.text('自动'), findsOneWidget);
    expect(find.textContaining('request 199 handled'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pumpPage(
      tester,
      BaotaDockerDetailPage(serverId: 7, container: container),
      client: client,
    );
    expect(find.text('demo-app'), findsOneWidget);
    expect(find.text('容器 ID'), findsOneWidget);
    expect(find.text('172.17.0.2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('compose and https pages render on a narrow screen', (
    tester,
  ) async {
    _size(tester, const Size(320, 640));

    await _pumpPage(
      tester,
      BaotaComposeTemplatesPage(serverId: 7),
      client: client,
    );
    expect(find.text('web-stack'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pumpPage(
      tester,
      BaotaComposeDeployPage(serverId: 7),
      client: client,
    );
    expect(find.text('web-stack'), findsWidgets);
    await tester.pumpWidget(const SizedBox());

    await _pumpPage(
      tester,
      BaotaComposeTaskPage(
        serverId: 7,
        task: const BaotaComposeTask(taskId: 'dc_1'),
        projectName: 'web-stack',
      ),
      client: client,
    );
    expect(find.text('后台运行'), findsOneWidget);
    expect(find.textContaining('pulling image'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pumpPage(tester, BaotaToolsPage(serverId: 7), client: client);
    expect(find.text('HTTPS'), findsOneWidget);
    expect(find.text('严格 HTTPS'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('new pages keep English labels inside the layout', (
    tester,
  ) async {
    _size(tester, const Size(340, 720));
    const en = Locale('en');

    await _pumpPage(
      tester,
      BaotaDockerLogsPage(serverId: 7, container: container),
      client: client,
      locale: en,
    );
    expect(find.text('Auto'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pumpPage(
      tester,
      BaotaDockerDetailPage(serverId: 7, container: container),
      client: client,
      locale: en,
    );
    expect(find.text('Container ID'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pumpPage(
      tester,
      BaotaComposeTemplatesPage(serverId: 7),
      client: client,
      locale: en,
    );
    expect(find.text('Compose templates'), findsWidgets);
    await tester.pumpWidget(const SizedBox());

    await _pumpPage(
      tester,
      BaotaComposeDeployPage(serverId: 7),
      client: client,
      locale: en,
    );
    expect(find.text('Deploy project'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pumpPage(
      tester,
      BaotaToolsPage(serverId: 7),
      client: client,
      locale: en,
    );
    expect(find.text('HTTPS'), findsOneWidget);
    expect(find.text('Strict HTTPS'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('compose editor asks before discarding unsaved YAML', (
    tester,
  ) async {
    _size(tester, const Size(360, 720));
    await _pumpPage(
      tester,
      BaotaComposeTemplateEditorPage(serverId: 7),
      client: client,
    );

    await tester.enterText(
      find.byType(CupertinoTextField).last,
      'services:\n  web:\n    image: nginx',
    );
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('放弃修改？'), findsOneWidget);
    expect(find.text('放弃'), findsOneWidget);

    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('database status page ends loading when client init fails', (
    tester,
  ) async {
    _size(tester, const Size(360, 720));
    await tester.pumpWidget(
      _app(
        BaotaDatabaseStatusPage(serverId: 7),
        overrides: [
          baotaClientProvider.overrideWith(
            (ref, id) async => throw StateError('client unavailable'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('加载宝塔数据失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('container detail polling never overlaps requests', (
    tester,
  ) async {
    _size(tester, const Size(360, 720));
    detailMaxActive = 0;

    await tester.pumpWidget(
      _host(
        BaotaDockerDetailPage(
          serverId: 7,
          container: container,
          refreshInterval: const Duration(milliseconds: 40),
        ),
        client: client,
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }

    expect(detailMaxActive, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('compose task page reports persistent polling failures', (
    tester,
  ) async {
    _size(tester, const Size(360, 720));
    taskLogsFail = true;

    await tester.pumpWidget(
      _host(
        BaotaComposeTaskPage(
          serverId: 7,
          task: const BaotaComposeTask(taskId: 'dc_1'),
          projectName: 'web-stack',
          pollInterval: const Duration(milliseconds: 40),
        ),
        client: client,
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }

    expect(find.text('无法读取部署进度，任务可能仍在后台运行。'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('状态未知'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('legacy panels keep the redirect switch disabled', (
    tester,
  ) async {
    _size(tester, const Size(360, 720));
    httpsUnavailable = true;

    await _pumpPage(tester, BaotaToolsPage(serverId: 7), client: client);

    // 老面板没有 get_https_settings：整块区域降级成“读不到状态”，两个开关
    // 都在、都禁用，而不是被一张错误说明替换掉。
    expect(find.text('HTTPS'), findsOneWidget);
    // 老面板没有 get_https_settings，但严格模式仍能从 get_https_mode 读到；
    // 全局跳转读不到就保持禁用。
    expect(find.text('严格 HTTPS'), findsOneWidget);
    expect(find.text('当前面板版本不支持读取全局跳转状态'), findsOneWidget);
    final switches = tester
        .widgetList<CupertinoSwitch>(find.byType(CupertinoSwitch))
        .toList();
    expect(switches, hasLength(2));
    // 严格模式仍能从 get_https_mode 读到，所以第一个开关可用。
    expect(switches.first.onChanged, isNotNull);
    expect(switches.last.onChanged, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('partial https responses keep the redirect switch disabled', (
    tester,
  ) async {
    _size(tester, const Size(360, 720));
    httpsPartial = true;

    await _pumpPage(tester, BaotaToolsPage(serverId: 7), client: client);

    // 只返回了严格模式：严格模式开关可用，全局跳转仍为未知并禁用。
    expect(find.text('严格 HTTPS'), findsOneWidget);
    expect(find.text('当前面板版本不支持读取全局跳转状态'), findsOneWidget);
    final switches = tester
        .widgetList<CupertinoSwitch>(find.byType(CupertinoSwitch))
        .toList();
    expect(switches, hasLength(2));
    expect(switches.first.onChanged, isNotNull);
    expect(switches.last.onChanged, isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

/// 只按接口返回固定数据的假面板，不走真实网络。
///
/// 之前用 HttpServer + runAsync 模拟面板，但 flutter test 的假时间会让
/// socket 的 future 一直悬挂，页面永远停在骨架屏。这里直接覆写 [post]，
/// 由页面自己的 API 层解析同一份返回值。
class _FakePanelClient extends BaotaClient {
  _FakePanelClient({
    required ({bool taskLogsFail, bool httpsUnavailable, bool httpsPartial})
    Function()
    state,
    required void Function() onDetailStart,
    required void Function() onDetailEnd,
  }) : _state = state,
       _onDetailStart = onDetailStart,
       _onDetailEnd = onDetailEnd,
       super(
         baseUrl: 'http://127.0.0.1:1',
         apiKey: 'test-api-key',
         userAgent: 'FeatherStack-Test',
       );

  final ({bool taskLogsFail, bool httpsUnavailable, bool httpsPartial})
  Function()
  _state;
  final void Function() _onDetailStart;
  final void Function() _onDetailEnd;

  /// 页面里 `post` 与 `postForm` 两条通道都会用到，统一走这里。
  Future<dynamic> _respond(
    String endpoint, [
    Map<String, Object?> params = const {},
    bool failOnStatusFalse = false,
    Map<String, Object?> query = const {},
    Map<String, Object?> fields = const {},
  ]) async {
    final state = _state();
    final action = query['action'] ?? params['action'] ?? fields['action'];
    var payload = <String, Object?>{'status': true, 'msg': 'ok'};
    if (endpoint == '/btdocker/container/get_logs' ||
        endpoint == '/btdocker/container/get_log') {
      final logs = List.generate(
        200,
        (index) =>
            '2026-12-12 21:00:00 INFO request $index handled '
            'with a fairly long message to exercise wrapping',
      ).join('\n');
      payload = {
        'status': true,
        'msg': {'logs': logs},
      };
    } else if (endpoint == '/btdocker/container/get_container_info' ||
        endpoint == '/btdocker/container/get_find') {
      _onDetailStart();
      _onDetailEnd();
      payload = {
        'status': true,
        'msg': {
          'Id': '0123456789abcdef0123456789abcdef0123456789abcdef',
          'Name': '/demo-app',
          'Created': '2026-12-01T10:00:00Z',
          'State': {
            'Status': 'running',
            'StartedAt': '2026-12-11T08:00:00Z',
            'RestartCount': 3,
          },
          'Config': {
            'Image': 'nginx:latest',
            'Cmd': ['nginx', '-g', 'daemon off;'],
            'Env': [
              'PATH=/usr/local/bin',
              'A_VERY_LONG_ENVIRONMENT_VARIABLE=some-long-value-that-wraps',
            ],
            'Labels': <String, Object?>{},
          },
          'HostConfig': {
            'Memory': 536870912,
            'CpuQuota': 50000,
            'RestartPolicy': {'Name': 'unless-stopped'},
            'Binds': ['/srv/demo:/usr/share/nginx/html'],
          },
          'NetworkSettings': {
            'Networks': {
              'bridge': {'IPAddress': '172.17.0.2'},
            },
            'Ports': {
              '80/tcp': [
                {'HostIp': '0.0.0.0', 'HostPort': '8080'},
              ],
            },
          },
        },
      };
    } else if (endpoint == '/btdocker/compose/template_list') {
      payload = {
        'status': true,
        'msg': [
          {'id': 3, 'name': 'web-stack', 'remark': '生产环境 Web 服务'},
          {'id': 4, 'name': 'monitoring', 'remark': 'Prometheus 与 Grafana'},
        ],
      };
    } else if (endpoint == '/btdocker/compose/get_template') {
      payload = {'status': true, 'msg': 'services:\n  web:\n    image: nginx'};
    } else if (endpoint == '/btdocker/compose/task_logs') {
      payload = state.taskLogsFail
          ? {'status': false, 'msg': 'boom'}
          : {
              'status': true,
              'msg': {
                'status': 'deploying',
                'logs': '[INFO] pulling image\n[INFO] creating container',
              },
            };
    } else if (action == 'get_https_settings') {
      if (state.httpsUnavailable) {
        payload = {'status': false, 'msg': '接口不存在'};
      } else if (state.httpsPartial) {
        payload = {
          'status': true,
          'data': {'https_mode': 1},
        };
      } else {
        payload = {
          'status': true,
          'data': {'https_mode': 1, 'http2https': 0},
        };
      }
    } else if (action == 'get_https_mode') {
      payload = {'status': true, 'msg': true};
    }
    // 和真实客户端一样处理 status:false（写接口失败时抛出面板消息）。
    if (failOnStatusFalse) {
      final status = payload['status'];
      if (status == false || status == 'false' || status == 0) {
        final message = '${payload['msg'] ?? ''}'.trim();
        throw ApiBusinessException(400, message.isEmpty ? '宝塔接口返回失败' : message);
      }
    }
    return payload;
  }

  @override
  Future<dynamic> post(
    String endpoint, [
    Map<String, Object?> params = const {},
    bool failOnStatusFalse = false,
    Map<String, Object?> query = const {},
    bool tolerateEmpty = false,
  ]) => _respond(endpoint, params, failOnStatusFalse, query, params);

  @override
  Future<dynamic> postForm(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? fields,
  }) => _respond(path, const {}, false, query ?? const {}, fields ?? const {});

  @override
  Future<Object?> getSigned(String path, {Map<String, dynamic>? query}) =>
      _respond(path, const {}, false, query ?? const {}, const {});

  @override
  Future<dynamic> postWithTimeout(
    String endpoint,
    Map<String, Object?> params, {
    bool failOnStatusFalse = false,
    Duration? timeout,
  }) => _respond(endpoint, params, failOnStatusFalse, const {}, params);
}
