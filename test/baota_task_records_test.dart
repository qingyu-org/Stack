import 'dart:convert';
import 'dart:io';

import 'package:featherstack/core/network/baota_client.dart';
import 'package:featherstack/data/api/baota/baota_task_api.dart';
import 'package:featherstack/data/dto/baota/baota_extra_dtos.dart';
import 'package:flutter_test/flutter_test.dart';

/// 按真实面板 v13 的行为响应：`/task` 一律返回 `[]`，任务记录在
/// `/data?action=getData&table=tasks`，实时输出在 `GetTaskSpeed`。
class _V13Panel {
  _V13Panel({this.running = true});

  bool running;

  Future<HttpServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      request.response.headers.contentType = ContentType.json;
      final path = request.uri.path;
      final action = request.uri.queryParameters['action'] ?? '';
      if (path == '/task') {
        request.response.write('[]');
      } else if (path == '/data' && action == 'getData') {
        request.response.write(
          jsonEncode({
            'data': running
                ? [
                    {
                      'id': 18,
                      'name': '安装[mysql-73]',
                      'type': 'execshell',
                      'status': '-1',
                      'addtime': '2026-12-23 00:31:08',
                      'start': 1797957068,
                      'end': null,
                    },
                    {
                      'id': 17,
                      'name': '安装[mysql-44]',
                      'type': 'execshell',
                      'status': '1',
                      'addtime': '2026-12-23 00:30:25',
                      'start': 1797957025,
                      'end': 1797957037,
                    },
                  ]
                : [
                    {
                      'id': 18,
                      'name': '安装[mysql-73]',
                      'type': 'execshell',
                      'status': '1',
                      'addtime': '2026-12-23 00:31:08',
                      'start': 1797957068,
                      'end': 1797957080,
                    },
                  ],
          }),
        );
      } else if (path == '/files' && action == 'GetTaskSpeed') {
        request.response.write(
          jsonEncode(
            running
                ? {
                    'name': '安装[mysql-73]',
                    'execstr':
                        'cd /www/server/panel/install && /bin/bash install_soft.sh 3 install mysql 73 ',
                    'msg': '正在下载安装包...\n===> Compiling MySQL 73',
                    'isDownload': true,
                    'task': [
                      {
                        'id': 18,
                        'status': '-1',
                        'name': '安装[mysql-73]',
                        'type': 'execshell',
                      },
                    ],
                  }
                : {'status': false, 'msg': '当前没有任务队列在执行-2!'},
          ),
        );
      } else if (path == '/files' && action == 'GetExecShellMsg') {
        request.response.write(jsonEncode('FILE_SHELL_EMPTY'));
      } else {
        request.response.write('{}');
      }
      await request.response.close();
    });
    return server;
  }
}

Future<BaotaClient> _startClient(_V13Panel panel) async {
  final server = await panel.start();
  final client = BaotaClient(
    baseUrl: 'http://127.0.0.1:${server.port}',
    apiKey: 'panel-key',
    userAgent: 'FeatherStack-Test',
  );
  addTearDown(() async {
    client.dispose();
    await server.close(force: true);
  });
  return client;
}

void main() {
  test('task records come from the tasks table, newest first', () async {
    final client = await _startClient(_V13Panel());

    final tasks = await BaotaTaskApi(client).listTaskRecords();

    expect(tasks.map((t) => t.id), ['18', '17']);
    final running = tasks.first;
    expect(running.name, '安装[mysql-73]');
    expect(running.isRunning, isTrue);
    expect(running.start, 1797957068);
    expect(running.end, isNull);
    // 已结束的任务：状态 `1` 与起止时间都要读出来，才能显示“用时”。
    expect(tasks.last.isFinished, isTrue);
    expect(tasks.last.elapsedOrNull, const Duration(seconds: 12));
    expect(tasks.last.elapsedTextOrEmpty, '12 秒');
  });

  test(
    'get_task_lists stays empty on panel v13 (why the page was blank)',
    () async {
      final client = await _startClient(_V13Panel());

      expect(await BaotaTaskApi(client).listRecentTasks(), isEmpty);
    },
  );

  test('GetTaskSpeed gives the live script output and task id', () async {
    final client = await _startClient(_V13Panel());

    final progress = await BaotaTaskApi(client).getTaskSpeed();

    expect(progress, isNotNull);
    expect(progress!.name, '安装[mysql-73]');
    expect(progress.taskId, '18');
    expect(progress.isDownloading, isTrue);
    expect(progress.log, contains('Compiling MySQL 73'));
    expect(progress.execString, contains('install_soft.sh 3 install mysql 73'));
  });

  test('no running task is null progress, not an error', () async {
    final panel = _V13Panel(running: false);
    final client = await _startClient(panel);

    expect(await BaotaTaskApi(client).getTaskSpeed(), isNull);
    // 任务结束后记录仍然能读到，页面不会因此变空。
    final tasks = await BaotaTaskApi(client).listTaskRecords();
    expect(tasks.single.isFinished, isTrue);
    expect(tasks.single.elapsedOrNull, const Duration(seconds: 12));
  });
}
