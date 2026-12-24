import 'dart:convert';
import 'dart:io';

import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/core/network/network_exceptions.dart';
import 'package:featherstack/data/api/baota/baota_task_api.dart';
import 'package:flutter_test/flutter_test.dart';

/// 一个只实现 `get_task_lists` 的假面板。
///
/// 和正式面板一样按 `status` 过滤：`0` 排队、`-1` 执行中、`1` 已结束；
/// 不传时返回全部（模拟默认列表）。
class _FakeTaskPanel {
  _FakeTaskPanel(this.tasks, {this.emptyMessage});

  final List<Map<String, Object?>> tasks;

  /// 非空时模拟面板用 `status:false` 回复消息，而不是返回任务列表。
  final String? emptyMessage;
  final List<Map<String, String>> requests = [];

  Future<HttpServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final bodyText = await utf8.decoder.bind(request).join();
      // 客户端把 action 提到 query，业务参数（如 status）留在表单体里。
      final body = bodyText.isEmpty
          ? <String, String>{}
          : Uri.splitQueryString(bodyText);
      requests.add({...body, ...request.uri.queryParameters});
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path != '/task') {
        request.response.write('{}');
        await request.response.close();
        return;
      }
      final status = int.tryParse(
        request.uri.queryParameters['status'] ?? body['status'] ?? '',
      );
      final message = emptyMessage;
      if (message != null) {
        request.response.write(jsonEncode({'status': false, 'msg': message}));
        await request.response.close();
        return;
      }
      final selected = status == null
          ? tasks
          : [
              for (final task in tasks)
                if ('${task['status']}' == '$status') task,
            ];
      request.response.write(jsonEncode(selected));
      await request.response.close();
    });
    return server;
  }
}

void main() {
  const runningTask = <String, Object?>{
    'id': 27350,
    'name': '安装[mysql-5.7]',
    'status': -1,
    'msg': '',
    'addtime': '2026-12-22 21:27:05',
    'log': '27000K ........ 23% 972K 57s',
  };
  const finishedTask = <String, Object?>{
    'id': 27100,
    'name': '备份数据库',
    'status': 1,
    'addtime': '2026-12-22 20:10:00',
  };

  Future<BaotaClient> startClient(_FakeTaskPanel panel) async {
    final server = await panel.start();
    final client = BaotaClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      apiKey: 'test-key',
      userAgent: 'FeatherStack-Test',
    );
    addTearDown(() async {
      client.dispose();
      await server.close(force: true);
    });
    return client;
  }

  test('reads running install tasks through the per-status filter', () async {
    final panel = _FakeTaskPanel([
      const {...runningTask},
      const {...finishedTask},
    ]);
    final client = await startClient(panel);

    final tasks = await BaotaTaskApi(client).listRecentTasks();

    // 排队、执行中、已结束各查一次：`-3` 这类“全部”过滤并不被所有面板支持，
    // 只查一个状态会把正在进行的安装任务漏掉。
    expect(panel.requests.map((r) => r['status']), ['0', '-1', '1']);
    expect(tasks.map((t) => t.id), ['27100', '27350']);
    final install = tasks.last;
    expect(install.name, '安装[mysql-5.7]');
    expect(install.isRunning, isTrue);
    expect(install.progress, 23);
    expect(install.createdAtOrNull, DateTime(2026, 12, 22, 21, 27, 5));
  });

  test('an explicit "no tasks" reply is an empty queue', () async {
    final client = await startClient(
      _FakeTaskPanel(const [], emptyMessage: '暂无任务'),
    );

    expect(await BaotaTaskApi(client).listRecentTasks(), isEmpty);
  });

  test('other panel errors still surface instead of looking empty', () async {
    final client = await startClient(
      _FakeTaskPanel(const [], emptyMessage: '权限不足'),
    );

    await expectLater(
      BaotaTaskApi(client).listRecentTasks(),
      throwsA(isA<ApiBusinessException>()),
    );
  });

  test('findTask never returns an unrelated historical task', () async {
    final client = await startClient(
      _FakeTaskPanel([
        const {...finishedTask},
      ]),
    );
    final api = BaotaTaskApi(client);

    expect(await api.findTask('27100'), isNotNull);
    // 面板忽略 `task_id` 时返回的是默认列表，不能把第一条任务当成结果。
    expect(await api.findTask('99999'), isNull);
  });
}
