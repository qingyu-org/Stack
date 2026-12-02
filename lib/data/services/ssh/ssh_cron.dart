import 'dart:convert';
import 'dart:math';

import 'ssh_connection.dart';
import 'ssh_files.dart';

/// 用户级 crontab 中的一条任务。
class SshCronEntry {
  const SshCronEntry({
    required this.lineIndex,
    required this.raw,
    required this.expression,
    required this.command,
    required this.enabled,
  });

  /// 在原始 crontab 文本中的行号（从 0 开始）。
  final int lineIndex;
  final String raw;
  final String expression;
  final String command;
  final bool enabled;

  String get schedule => expression;
}

class SshCronList {
  const SshCronList({required this.lines, required this.entries});

  /// 原始行，保留注释、环境变量和空行；保存时整体写回。
  final List<String> lines;
  final List<SshCronEntry> entries;
}

/// 保存时发现远端 crontab 已被其他操作修改。
class SshCronConflictException extends SshConnectionException {
  const SshCronConflictException() : super('计划任务已被其他操作修改，请刷新后重试');
}

/// 通过 SSH 管理当前用户的 crontab。
///
/// 只读写 `crontab -l` / `crontab <file>`，不会碰 `/etc/cron*`，也不会自动
/// 使用 sudo。写入前先在远端生成临时文件并整体替换，避免半截写入。
class SshCronService {
  static const _readCommand = '''
if ! command -v crontab >/dev/null 2>&1; then
  printf '__FT_NO_CRONTAB__\\n'
  exit 127
fi
crontab -l 2>/dev/null || true
''';

  Future<SshCronList> load(SshConnection connection) async {
    final result = await connection.run(
      _readCommand,
      timeout: const Duration(seconds: 12),
    );
    if (result.stdout.contains('__FT_NO_CRONTAB__')) {
      throw const SshConnectionException('该主机没有安装 crontab 命令');
    }
    final lines = result.stdout
        .split('\n')
        .map((line) => line.trimRight())
        .toList(growable: true);
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return SshCronList(lines: lines, entries: parse(lines));
  }

  List<SshCronEntry> parse(List<String> lines) {
    final entries = <SshCronEntry>[];
    for (var i = 0; i < lines.length; i++) {
      final entry = _parseLine(lines[i], i);
      if (entry != null) entries.add(entry);
    }
    return entries;
  }

  SshCronEntry? _parseLine(String line, int index) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return null;
    var enabled = true;
    var body = trimmed;
    if (body.startsWith('#')) {
      final candidate = body.substring(1).trimLeft();
      if (!_looksLikeCron(candidate)) return null;
      enabled = false;
      body = candidate;
    } else if (!_looksLikeCron(body)) {
      return null;
    }
    if (body.startsWith('@')) {
      final parts = body.split(RegExp(r'\s+'));
      return SshCronEntry(
        lineIndex: index,
        raw: line,
        expression: parts.first,
        command: parts.skip(1).join(' '),
        enabled: enabled,
      );
    }
    final parts = body.split(RegExp(r'\s+'));
    if (parts.length < 6) return null;
    return SshCronEntry(
      lineIndex: index,
      raw: line,
      expression: parts.take(5).join(' '),
      command: parts.skip(5).join(' '),
      enabled: enabled,
    );
  }

  bool _looksLikeCron(String value) {
    final parts = value.split(RegExp(r'\s+'));
    if (value.startsWith('@')) {
      return parts.length >= 2;
    }
    if (parts.length < 6) return false;
    return parts
        .take(5)
        .every((field) => RegExp(r'^[\d*/,\-A-Za-z?]+$').hasMatch(field));
  }

  /// 整体写回 crontab，保留原有顺序。
  ///
  /// [expected] 是页面加载时看到的原始行；写入前会重新读取远端并比较，
  /// 如果期间被其他工具修改，则中止写入，避免覆盖并发变更。
  Future<void> save(
    SshConnection connection,
    List<String> lines, {
    required List<String> expected,
  }) async {
    final current = await load(connection);
    if (!_sameLines(current.lines, expected)) {
      throw const SshCronConflictException();
    }
    final content = lines.isEmpty ? '' : '${lines.join('\n')}\n';
    final suffix = Random.secure().nextInt(1 << 32).toRadixString(16);
    final tmp =
        '/tmp/.featherstack-crontab-'
        '${DateTime.now().microsecondsSinceEpoch}-$suffix';
    await SshFileService().writeBytes(connection, tmp, utf8.encode(content));
    try {
      final result = await connection.run(
        "crontab '$tmp' && rm -f '$tmp'",
        timeout: const Duration(seconds: 15),
      );
      if (!result.isSuccess) {
        throw SshConnectionException(
          result.stderr.trim().isEmpty ? '更新 crontab 失败' : result.stderr.trim(),
        );
      }
    } catch (_) {
      await connection.run("rm -f '$tmp'");
      rethrow;
    }
  }

  String enabledLine(SshCronEntry entry) {
    if (entry.enabled) return entry.raw;
    final trimmed = entry.raw.trimLeft();
    if (!trimmed.startsWith('#')) return entry.raw;
    return trimmed.substring(1).trimLeft();
  }

  String disabledLine(SshCronEntry entry) {
    if (!entry.enabled) return entry.raw;
    return '# ${entry.raw}';
  }

  bool _sameLines(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
