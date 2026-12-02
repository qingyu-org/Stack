import 'dart:convert';

import 'ssh_connection.dart';
import 'ssh_files.dart';

/// `~/.ssh/authorized_keys` 中的一条公钥。
class SshAuthorizedKey {
  const SshAuthorizedKey({
    required this.lineIndex,
    required this.raw,
    required this.type,
    required this.key,
    required this.comment,
  });

  final int lineIndex;
  final String raw;
  final String type;
  final String key;
  final String comment;

  String get shortKey => key.length <= 16
      ? key
      : '${key.substring(0, 8)}…${key.substring(key.length - 8)}';
}

class SshAuthorizedKeys {
  const SshAuthorizedKeys({
    required this.path,
    required this.lines,
    required this.keys,
  });

  final String path;
  final List<String> lines;
  final List<SshAuthorizedKey> keys;
}

/// 保存时发现远端 authorized_keys 已被其他操作修改。
class SshKeysConflictException extends SshConnectionException {
  const SshKeysConflictException() : super('授权公钥已被其他操作修改，请刷新后重试');
}

/// 通过 SFTP 读取/写回远端 `authorized_keys`。
///
/// 写入前会备份为 `authorized_keys.featherstack.bak`，并且只替换该文件，
/// 不会把私钥上传到远端。
class SshKeysService {
  static const _homeCommand = r'printf "%s\n" "$HOME"';

  Future<SshAuthorizedKeys> load(SshConnection connection) async {
    final home = await _home(connection);
    final path = '$home/.ssh/authorized_keys';
    final exists = await connection.run(
      "test -f '$path' && echo yes || echo no",
      timeout: const Duration(seconds: 8),
    );
    if (exists.stdout.trim() != 'yes') {
      return SshAuthorizedKeys(path: path, lines: const [], keys: const []);
    }
    final bytes = await SshFileService().readBytes(
      connection,
      path,
      maxBytes: 512 * 1024,
    );
    final content = utf8.decode(bytes, allowMalformed: true);
    final lines = content.split('\n').toList(growable: true);
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    return SshAuthorizedKeys(path: path, lines: lines, keys: parse(lines));
  }

  List<SshAuthorizedKey> parse(List<String> lines) {
    final keys = <SshAuthorizedKey>[];
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final parts = trimmed.split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      final type = parts[0];
      if (!_isKeyType(type)) continue;
      keys.add(
        SshAuthorizedKey(
          lineIndex: i,
          raw: lines[i],
          type: type,
          key: parts[1],
          comment: parts.length > 2 ? parts.skip(2).join(' ') : '',
        ),
      );
    }
    return keys;
  }

  bool _isKeyType(String type) {
    return type == 'ssh-rsa' ||
        type == 'ssh-dss' ||
        type == 'ssh-ed25519' ||
        type.startsWith('ecdsa-sha2-') ||
        type.startsWith('sk-ssh-') ||
        type.startsWith('sk-ecdsa-');
  }

  bool isValidPublicKey(String line) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return false;
    if (!_isKeyType(parts[0])) return false;
    return RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(parts[1]);
  }

  Future<void> save(
    SshConnection connection,
    List<String> lines, {
    required List<String> expected,
  }) async {
    final current = await load(connection);
    if (!_sameLines(current.lines, expected)) {
      throw const SshKeysConflictException();
    }
    final home = await _home(connection);
    final dir = '$home/.ssh';
    final path = '$dir/authorized_keys';
    final temp = '$dir/authorized_keys.featherstack.tmp';

    final prepared = await connection.run(
      r'mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"',
      timeout: const Duration(seconds: 10),
    );
    if (!prepared.isSuccess) {
      throw SshConnectionException(
        prepared.stderr.trim().isEmpty
            ? '无法准备 ~/.ssh 目录'
            : prepared.stderr.trim(),
      );
    }

    final exists = await connection.run(
      "test -f '$path' && echo yes || echo no",
      timeout: const Duration(seconds: 8),
    );
    if (exists.stdout.trim() == 'yes') {
      final backup = await connection.run(
        r'cp -a "$HOME/.ssh/authorized_keys" '
        r'"$HOME/.ssh/authorized_keys.featherstack.bak"',
        timeout: const Duration(seconds: 10),
      );
      if (!backup.isSuccess) {
        throw SshConnectionException(
          backup.stderr.trim().isEmpty
              ? '备份 authorized_keys 失败，已中止写入'
              : backup.stderr.trim(),
        );
      }
    }

    final content = lines.isEmpty ? '' : '${lines.join('\n')}\n';
    try {
      // 先写同目录临时文件，再原子替换，避免中断时留下半截 authorized_keys。
      await SshFileService().writeBytes(connection, temp, utf8.encode(content));
      final moved = await connection.run(
        "chmod 600 '$temp' && mv -f '$temp' '$path'",
        timeout: const Duration(seconds: 10),
      );
      if (!moved.isSuccess) {
        throw SshConnectionException(
          moved.stderr.trim().isEmpty
              ? '替换 authorized_keys 失败'
              : moved.stderr.trim(),
        );
      }
    } catch (_) {
      await connection.run(
        "rm -f '$temp'",
        timeout: const Duration(seconds: 8),
      );
      rethrow;
    }
  }

  bool _sameLines(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<String> _home(SshConnection connection) async {
    final result = await connection.run(
      _homeCommand,
      timeout: const Duration(seconds: 8),
    );
    final home = result.stdout.trim();
    if (!home.startsWith('/')) {
      throw const SshConnectionException('无法确定远端用户主目录');
    }
    return home.replaceAll(RegExp(r'/+$'), '');
  }
}
