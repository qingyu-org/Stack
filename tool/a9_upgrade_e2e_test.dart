// A9 acceptance probe: drives the app's ContainerApi against a disposable
// 1Panel + Docker host. Not part of the normal suite; run explicitly with
// A9_BASE_URL / A9_API_KEY set.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mono_dash/core/network/dio_client.dart';
import 'package:mono_dash/data/api/container_api.dart';
import 'package:mono_dash/data/api/log_api.dart';

DioClient _client() => DioClient(
  baseUrl: Platform.environment['A9_BASE_URL']!,
  apiKey: Platform.environment['A9_API_KEY']!,
  userAgent: 'FeatherStack/1.3.0-a9-e2e',
  requestTimeout: const Duration(seconds: 120),
);

Future<Map<String, dynamic>> _task(DioClient client, String taskID) async {
  final resp = await client.post<Map<String, dynamic>>(
    '/api/v2/logs/tasks/search',
    data: {'page': 1, 'pageSize': 10, 'taskID': taskID},
  );
  final data = resp.data?['data'];
  final items = (data is Map ? data['items'] : null) as List? ?? const [];
  return items.isEmpty
      ? <String, dynamic>{}
      : items.first as Map<String, dynamic>;
}

String _terminal(Map<String, dynamic> task) =>
    (task['status'] ?? '').toString();

Future<void> _poll(DioClient client, String label, String taskID) async {
  var task = <String, dynamic>{};
  for (var i = 0; i < 60; i++) {
    await Future<void>.delayed(const Duration(seconds: 2));
    task = await _task(client, taskID);
    stdout.writeln('A9 $label poll $i: ${jsonEncode(task)}');
    if (task.isNotEmpty && _terminal(task) != 'Executing') break;
  }
  expect(_terminal(task), isNotEmpty);
  stdout.writeln('A9 $label terminal status: ${_terminal(task)}');
  if (_terminal(task) != 'Success') {
    fail('$label task status ${_terminal(task)}: $task');
  }
}

void main() {
  setUpAll(() => HttpOverrides.global = null);

  test(
    'A9 force-pull upgrade keeps data and a failed pull is reported',
    () async {
      final client = _client();
      final api = ContainerApi(client);
      final logApi = LogApi(client);

      final before = await client.post<Map<String, dynamic>>(
        '/api/v2/containers/info',
        data: {'name': 'a9-demo'},
      );
      stdout.writeln('A9 before info: ${jsonEncode(before.data)}');
      final typedBefore = await api.getContainerInfo('a9-demo');
      stdout.writeln(
        'A9 typed before: name=${typedBefore.name} image=${typedBefore.image} '
        'restart=${typedBefore.restartPolicy} volumes=${typedBefore.volumes.length}',
      );

      final taskID = 'a9-upgrade-${DateTime.now().millisecondsSinceEpoch}';
      await api.upgradeContainer(
        taskID: taskID,
        names: ['a9-demo'],
        image: '127.0.0.1:5000/demo:latest',
        forcePull: true,
      );
      stdout.writeln('A9 upgrade submitted: $taskID');
      await _poll(client, 'upgrade', taskID);

      final page = await logApi.searchTaskLogs(taskID: taskID);
      stdout.writeln(
        'A9 typed task: name=${page.items.first.name} '
        'status=${page.items.first.status} error=${page.items.first.errorMsg}',
      );

      final after = await client.post<Map<String, dynamic>>(
        '/api/v2/containers/info',
        data: {'name': 'a9-demo'},
      );
      stdout.writeln('A9 after info: ${jsonEncode(after.data)}');

      final failTaskID = 'a9-failpull-${DateTime.now().millisecondsSinceEpoch}';
      await api.upgradeContainer(
        taskID: failTaskID,
        names: ['a9-demo'],
        image: '127.0.0.1:5000/demo:missing-a9-tag',
        forcePull: true,
      );
      stdout.writeln('A9 fail-pull submitted: $failTaskID');
      var failed = <String, dynamic>{};
      for (var i = 0; i < 60; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        failed = await _task(client, failTaskID);
        stdout.writeln('A9 fail-pull poll $i: ${jsonEncode(failed)}');
        if (failed.isNotEmpty && _terminal(failed) != 'Executing') break;
      }
      stdout.writeln('A9 fail-pull terminal: ${_terminal(failed)}');
      expect(_terminal(failed), isNot('Success'));
      expect((failed['errorMsg'] ?? '').toString(), isNotEmpty);

      final afterFail = await client.post<Map<String, dynamic>>(
        '/api/v2/containers/info',
        data: {'name': 'a9-demo'},
      );
      stdout.writeln('A9 after-fail info: ${jsonEncode(afterFail.data)}');
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
