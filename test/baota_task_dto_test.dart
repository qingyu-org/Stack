import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/dto/baota/baota_extra_dtos.dart';

void main() {
  test('reads a bare task list', () {
    final tasks = BaotaBackgroundTask.listFromJson([
      {'id': 1, 'name': '安装[mysql-8.0]', 'status': 'running', 'progress': 10},
    ]);

    expect(tasks, hasLength(1));
    expect(tasks.single.name, '安装[mysql-8.0]');
    expect(tasks.single.isRunning, isTrue);
  });

  test('unwraps tasks nested under panel envelopes', () {
    final tasks = BaotaBackgroundTask.listFromJson({
      'status': true,
      'data': {
        'list': [
          {'id': 2, 'name': '安装[mysql-8.0]', 'status': 'running'},
        ],
      },
    });

    expect(tasks, hasLength(1));
    expect(tasks.single.id, '2');
  });

  test('reads tasks from the msg field', () {
    final tasks = BaotaBackgroundTask.listFromJson({
      'status': true,
      'msg': [
        {'id': 3, 'name': '安装[redis]', 'status': 'done'},
      ],
    });

    expect(tasks, hasLength(1));
    expect(tasks.single.name, '安装[redis]');
  });

  test('decodes task lists serialized as a JSON string', () {
    final tasks = BaotaBackgroundTask.listFromJson({
      'status': true,
      'msg': '[{"id": 4, "name": "安装[mysql-5.7]", "status": "running"}]',
    });

    expect(tasks, hasLength(1));
    expect(tasks.single.id, '4');
    expect(tasks.single.name, '安装[mysql-5.7]');
    expect(tasks.single.isRunning, isTrue);
  });

  test('returns an empty list for a malformed payload', () {
    expect(BaotaBackgroundTask.listFromJson('unexpected'), isEmpty);
    expect(
      BaotaBackgroundTask.listFromJson({'status': true, 'msg': ''}),
      isEmpty,
    );
  });

  test('maps baota numeric task states and keeps log tail', () {
    final tasks = BaotaBackgroundTask.listFromJson([
      {'id': 11, 'name': '安装[mysql-8.0]', 'status': 0, 'log': ''},
      {
        'id': 12,
        'name': '安装[mysql-8.0]',
        'status': -1,
        'log': 'downloading mysql\ninstalling mysql',
      },
      {
        'id': 13,
        'name': '安装[mysql-8.0]',
        'status': 1,
        'log': 'install finished',
      },
    ]);

    expect(tasks, hasLength(3));
    expect(tasks[0].isWaiting, isTrue);
    expect(tasks[0].isActive, isTrue);
    expect(tasks[0].isFinished, isFalse);

    expect(tasks[1].isRunning, isTrue);
    expect(tasks[1].isActive, isTrue);
    expect(tasks[1].isFinished, isFalse);
    expect(tasks[1].log, contains('installing mysql'));

    // 宝塔原始任务状态 1 只表示脚本结束，不代表安装检查通过。
    expect(tasks[2].isFinished, isTrue);
    expect(tasks[2].isRunning, isFalse);
    expect(tasks[2].isFailed, isFalse);
    expect(tasks[2].log, 'install finished');
  });

  test('reads progress from the task output when progress is not set', () {
    final task = BaotaBackgroundTask.fromJson({
      'id': 21,
      'name': '安装[mysql-5.7]',
      'status': -1,
      'log':
          'Downloading MySQL 5.7\n'
          '27000K ........................ 23% 972K 57s\n'
          '27350K ........................ 24% 1.38M 57s',
    });

    expect(task.progress, 24);
    expect(task.progressText, '24%');
    expect(task.isDownloading, isTrue);
    expect(task.isInstallLike, isTrue);
    expect(task.hasFailureLog, isFalse);
  });

  test('keeps the explicit progress field when the panel provides it', () {
    final task = BaotaBackgroundTask.fromJson({
      'id': 22,
      'name': '安装[mysql-5.7]',
      'status': 0,
      'progress': 12,
    });

    expect(task.progress, 12);
    expect(task.progressText, '');
    expect(task.isWaiting, isTrue);
  });

  test('detects failure lines in the install log', () {
    final task = BaotaBackgroundTask.fromJson({
      'id': 23,
      'name': '安装[mysql-5.7]',
      'status': 1,
      'log': 'Setting up mysql\n[Error] 下载 mysql-5.7 安装包失败\n',
    });

    expect(task.failureLine, '[Error] 下载 mysql-5.7 安装包失败');
    expect(task.hasFailureLog, isTrue);
  });

  test('parses the task creation time for matching installs', () {
    final task = BaotaBackgroundTask.fromJson({
      'id': 24,
      'name': '安装[mysql-5.7]',
      'status': -1,
      'addtime': '2026-12-22 21:27:05',
    });

    expect(task.createdAtOrNull, DateTime(2026, 12, 22, 21, 27, 5));
    final epoch = BaotaBackgroundTask.fromJson({
      'id': 25,
      'name': '安装[mysql-5.7]',
      'status': -1,
      'addtime': 1700000000,
    });
    expect(epoch.createdAtOrNull, isNotNull);
  });
}
