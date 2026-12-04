import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/domain/entities/panel_type.dart';
import 'package:featherstack/domain/entities/server.dart';
import 'package:featherstack/domain/entities/ssh_credentials.dart';

void main() {
  group('PanelType', () {
    test('all three panel types are supported', () {
      expect(PanelType.onePanel.supported, isTrue);
      expect(PanelType.baota.supported, isTrue);
      expect(PanelType.bareMetal.supported, isTrue);
    });

    test('defaults unknown or missing names to 1Panel', () {
      expect(PanelType.fromName(null), PanelType.onePanel);
      expect(PanelType.fromName('unknown'), PanelType.onePanel);
    });

    test('round-trips through Server JSON', () {
      final server = Server()
        ..host = '192.168.1.10'
        ..port = 10000
        ..panelType = PanelType.baota;

      final restored = Server.fromJson(server.toJson());

      expect(restored.panelType, PanelType.baota);
    });

    test('older saved servers without a type become 1Panel', () {
      final restored = Server.fromJson({'host': '192.168.1.10', 'port': 10000});

      expect(restored.panelType, PanelType.onePanel);
    });

    test('a saved server with an unknown type falls back to 1Panel', () {
      final restored = Server.fromJson({
        'host': '192.168.1.10',
        'port': 10000,
        'panelType': 'some-future-panel',
      });

      expect(restored.panelType, PanelType.onePanel);
    });

    test('Baota storage names survive a JSON round-trip', () {
      expect(PanelType.fromName('baota'), PanelType.baota);
      expect(PanelType.fromName('1panel'), PanelType.onePanel);
      expect(PanelType.fromName('baremetal'), PanelType.bareMetal);
    });

    test('Baota is a supported, connectable panel type', () {
      expect(PanelType.baota.supported, isTrue);
      expect(PanelType.onePanel.supported, isTrue);
      expect(PanelType.bareMetal.supported, isTrue);
    });

    test('SSH metadata round-trips through Server JSON', () {
      final server = Server()
        ..host = '10.0.0.5'
        ..port = 22
        ..panelType = PanelType.bareMetal
        ..sshUsername = 'deploy'
        ..sshAuthType = SshAuthType.privateKey
        ..sshHostKey = 'ssh-ed25519 SHA256:abc';

      final restored = Server.fromJson(server.toJson());

      expect(restored.isSshServer, isTrue);
      expect(restored.sshUsername, 'deploy');
      expect(restored.sshAuthType, SshAuthType.privateKey);
      expect(restored.sshHostKey, 'ssh-ed25519 SHA256:abc');
    });
  });
}
