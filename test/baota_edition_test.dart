import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/services/baota_probe_service.dart';
import 'package:featherstack/domain/entities/panel_edition.dart';
import 'package:featherstack/domain/entities/panel_type.dart';
import 'package:featherstack/domain/entities/server.dart';

void main() {
  final now = DateTime.utc(2026, 12, 2);
  final future = DateTime.utc(2027, 11, 30);

  String list({int pro = 0, int ltd = 0}) {
    return jsonEncode({'pro': pro, 'ltd': ltd, 'list': <Object>[]});
  }

  test('an active ltd timestamp means enterprise', () {
    final result = BaotaProbeService.parsePluginListEdition(
      list(pro: -1, ltd: future.millisecondsSinceEpoch ~/ 1000),
      now: now,
    );

    expect(result.edition, PanelEdition.enterprise);
    expect(result.note, contains('企业版'));
    expect(result.edition.isPro, isTrue);
    expect(result.edition.isEnterprise, isTrue);
  });

  test('a lifetime pro license means pro', () {
    final result = BaotaProbeService.parsePluginListEdition(
      list(pro: -1),
      now: now,
    );

    expect(result.edition, PanelEdition.pro);
    expect(result.note, contains('永久'));
  });

  test('expired enterprise falls back to an active pro license', () {
    final result = BaotaProbeService.parsePluginListEdition(
      list(
        pro: future.millisecondsSinceEpoch ~/ 1000,
        ltd: DateTime.utc(2025, 1, 1).millisecondsSinceEpoch ~/ 1000,
      ),
      now: now,
    );

    expect(result.edition, PanelEdition.pro);
  });

  test('no active license stays unknown', () {
    final result = BaotaProbeService.parsePluginListEdition(
      list(ltd: DateTime.utc(2025, 1, 1).millisecondsSinceEpoch ~/ 1000),
      now: now,
    );

    expect(result.edition, PanelEdition.unknown);
  });

  test('malformed plugin cache degrades to unknown', () {
    final result = BaotaProbeService.parsePluginListEdition(
      '<html>not json</html>',
      now: now,
    );

    expect(result.edition, PanelEdition.unknown);
  });

  test('license flag only trusts explicit values', () {
    expect(BaotaProbeService.parseLicenseFlag('True'), isTrue);
    expect(BaotaProbeService.parseLicenseFlag('1'), isTrue);
    expect(BaotaProbeService.parseLicenseFlag('False'), isFalse);
    expect(BaotaProbeService.parseLicenseFlag('0'), isFalse);
    expect(BaotaProbeService.parseLicenseFlag('garbled'), isNull);
    expect(BaotaProbeService.parseLicenseFlag(''), isNull);
  });

  test('enterprise override wins over auto-detection', () {
    final server = Server()
      ..panelType = PanelType.baota
      ..editionOverride = PanelEditionOverride.enterprise;

    expect(server.effectivePanelEdition, PanelEdition.enterprise);
    expect(server.isProActive, isTrue);
  });
}
