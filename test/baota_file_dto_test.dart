import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/dto/baota/baota_file_dtos.dart';

void main() {
  test('parses BaoTa directory rows without losing paths', () {
    final list = BaotaFileList.fromJson({
      'PATH': '/www/wwwroot',
      'DIR': ['site-a;4096;1700000000;755;root;;0;0;0;0;;0'],
      'FILES': ['index.html;128;1700000001;644;root;;0;0;0;0;;0'],
    });

    expect(list.path, '/www/wwwroot');
    expect(list.directories.single.name, 'site-a');
    expect(list.directories.single.path, '/www/wwwroot/site-a');
    expect(list.directories.single.permissions, '755');
    expect(list.files.single.size, 128);
    expect(list.files.single.path, '/www/wwwroot/index.html');
  });

  test('keeps root paths stable', () {
    final list = BaotaFileList.fromJson({
      'PATH': '/',
      'DIR': ['etc;4096;1700000000;755;root;;0;0;0;0;;0'],
      'FILES': [],
    });

    expect(list.directories.single.path, '/etc');
  });

  test('parses file body metadata used by the editor', () {
    final body = BaotaFileBody.fromJson({
      'data': 'server { listen 80; }',
      'size': 21,
      'encoding': 'utf-8',
      'only_read': false,
      'st_mtime': 1700000002,
    });

    expect(body.data, contains('listen 80'));
    expect(body.size, 21);
    expect(body.onlyRead, isFalse);
    expect(body.stMtime, 1700000002);
  });
}
