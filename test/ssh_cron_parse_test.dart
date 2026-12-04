import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/services/ssh/ssh_cron.dart';

void main() {
  final service = SshCronService();

  test('parses active and commented cron entries', () {
    final entries = service.parse([
      'MAILTO=""',
      '# a plain comment',
      '0 3 * * * /usr/local/bin/backup',
      '# 30 2 * * * /usr/local/bin/cleanup',
      '*/5 * * * * curl -fsS https://example.com/health',
    ]);

    expect(entries, hasLength(3));
    expect(entries[0].expression, '0 3 * * *');
    expect(entries[0].command, '/usr/local/bin/backup');
    expect(entries[0].enabled, isTrue);
    expect(entries[1].enabled, isFalse);
    expect(entries[1].command, '/usr/local/bin/cleanup');
    expect(entries[2].expression, '*/5 * * * *');
  });

  test('toggling keeps the line format valid', () {
    final entry = service.parse(['0 3 * * * /bin/backup']).single;
    final disabled = service.disabledLine(entry);
    expect(disabled.startsWith('# 0 3'), isTrue);

    final reParsed = service.parse([disabled]).single;
    expect(reParsed.enabled, isFalse);
    expect(service.enabledLine(reParsed), '0 3 * * * /bin/backup');
  });

  test('parses @reboot and @daily presets', () {
    final entries = service.parse([
      '@reboot /usr/local/bin/start-agent',
      '@daily /usr/local/bin/cleanup',
    ]);

    expect(entries, hasLength(2));
    expect(entries[0].expression, '@reboot');
    expect(entries[0].command, '/usr/local/bin/start-agent');
    expect(entries[1].expression, '@daily');
  });

  test('ignores non-cron comments and blank lines', () {
    expect(service.parse(['', '# backup notes', 'SHELL=/bin/sh']), isEmpty);
  });
}
