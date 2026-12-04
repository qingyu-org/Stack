import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/services/ssh/ssh_keys.dart';

void main() {
  final service = SshKeysService();

  test('parses authorized_keys entries and keeps comments', () {
    final keys = service.parse([
      'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITest test@example',
      '# ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQ disabled@example',
      '',
      'ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQ work key',
    ]);

    expect(keys, hasLength(2));
    expect(keys[0].type, 'ssh-ed25519');
    expect(keys[0].comment, 'test@example');
    expect(keys[0].shortKey, contains('…'));
    expect(keys[1].comment, 'work key');
  });

  test('rejects malformed public keys', () {
    expect(service.isValidPublicKey('ssh-ed25519 AAAA test'), isTrue);
    expect(service.isValidPublicKey('ssh-ed25519'), isFalse);
    expect(service.isValidPublicKey('no-key-type AAAA'), isFalse);
    expect(service.isValidPublicKey('ssh-rsa not-base64!!'), isFalse);
  });
}
