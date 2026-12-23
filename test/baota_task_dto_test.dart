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
    expect(BaotaBackgroundTask.listFromJson({'status': true, 'msg': ''}), isEmpty);
  });
}
