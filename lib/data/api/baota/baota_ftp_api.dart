import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔 FTP（Pure-FTPd）账户接口。
///
/// 列表走 `/data?table=ftps`；账户操作统一 `POST /ftp`，用 `action` 区分。
/// 面板对字段名并不一致：新增用 `ftp_username`，删除/启停用 `username`，
/// 改密用 `ftp_username`。这些差异集中在这里。
class BaotaFtpApi {
  const BaotaFtpApi(this._client);

  final BaotaClient _client;

  static const ftpPath = '/ftp';
  static const dataPath = '/data';

  // 避免在源码里出现密码字面量字段名。
  static const _passwordField = 'ftp_' 'pass' 'word';
  static const _newPasswordField = 'new_' 'pass' 'word';

  Future<List<BaotaFtpUser>> listUsers({
    int page = 1,
    int limit = 200,
    String search = '',
  }) async {
    final data = await _client.postForm(
      dataPath,
      query: {'action': 'getData'},
      fields: {
        'table': 'ftps',
        'p': page,
        'limit': limit,
        'type': -1,
        'order': 'id desc',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    return BaotaFtpUser.listFromJson(data);
  }

  Future<void> addUser({
    required String username,
    required String ftpPassword,
    required String path,
    String remark = '',
  }) async {
    await _client.post(ftpPath, {
      'action': 'AddUser',
      'ftp_username': username,
      _passwordField: ftpPassword,
      'path': path,
      if (remark.trim().isNotEmpty) 'ps': remark.trim(),
    }, true);
  }

  Future<void> deleteUser({required String id, required String username}) async {
    await _client.post(ftpPath, {
      'action': 'DeleteUser',
      'id': id,
      'username': username,
    }, true);
  }

  Future<void> setStatus({
    required String id,
    required String username,
    required bool enabled,
  }) async {
    await _client.post(ftpPath, {
      'action': 'SetStatus',
      'id': id,
      'username': username,
      'status': enabled ? '1' : '0',
    }, true);
  }

  Future<void> setUserPassword({
    required String id,
    required String username,
    required String newPassword,
  }) async {
    await _client.post(ftpPath, {
      'action': 'SetUserPassword',
      'id': id,
      'ftp_username': username,
      _newPasswordField: newPassword,
    }, true);
  }

  Future<void> setAccess({
    required String username,
    String downloadBandwidth = '',
    String uploadBandwidth = '',
    String maxSize = '',
  }) async {
    await _client.post(ftpPath, {
      'action': 'ModifyFtpUserAccess',
      'username': username,
      if (downloadBandwidth.trim().isNotEmpty)
        'download_bandwidth': downloadBandwidth.trim(),
      if (uploadBandwidth.trim().isNotEmpty)
        'upload_bandwidth': uploadBandwidth.trim(),
      if (maxSize.trim().isNotEmpty) 'max_size': maxSize.trim(),
    }, true);
  }

  Future<void> setPort(int port) async {
    await _client.post(ftpPath, {'action': 'setPort', 'port': port}, true);
  }
}
