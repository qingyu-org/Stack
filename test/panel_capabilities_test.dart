import 'package:flutter_test/flutter_test.dart';
import 'package:mono_dash/domain/entities/panel_capabilities.dart';
import 'package:mono_dash/domain/entities/panel_type.dart';

void main() {
  group('PanelCapabilities', () {
    test('baota exposes website core features only', () {
      final caps = PanelCapabilities.forPanel(PanelType.baota);

      expect(caps.websiteList, isTrue);
      expect(caps.websiteCreate, isTrue);
      expect(caps.websiteStartStop, isTrue);
      expect(caps.websiteDelete, isTrue);
      expect(caps.websiteDomains, isTrue);
      expect(caps.websiteSsl, isTrue);
      expect(caps.websiteLogs, isTrue);
      expect(caps.websiteAdvanced, isFalse);
      expect(caps.websiteConfig, isFalse);
      expect(caps.openResty, isFalse);
      expect(caps.baotaTools, isTrue);
    });

    test('1Panel keeps full website features', () {
      final caps = PanelCapabilities.forPanel(PanelType.onePanel);

      expect(caps.websiteAdvanced, isTrue);
      expect(caps.websiteGroups, isTrue);
      expect(caps.openResty, isTrue);
      expect(caps.proFeatures, isTrue);
      expect(caps.baotaTools, isFalse);
    });

    test('SSH servers expose files only', () {
      final caps = PanelCapabilities.forPanel(PanelType.bareMetal);

      expect(caps.files, isTrue);
      expect(caps.websiteList, isFalse);
      expect(caps.baotaTools, isFalse);
    });
  });
}
