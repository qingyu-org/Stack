import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:featherstack/presentation/features/servers/widgets/server_ip_visibility.dart';

void main() {
  test('maskServerIp hides IPv4 and keeps ports/names', () {
    final masked = maskServerIp('Ubuntu 22.04 · 1.2.3.4  ·  v1.2');
    expect(masked.contains('1.2.3.4'), isFalse);
    expect(masked.contains('v1.2'), isTrue);
    expect(maskServerIp('example.com:8080'), 'example.com:8080');
  });

  testWidgets('visibility button toggles the per-server state', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: CupertinoApp(
          home: CupertinoPageScaffold(
            child: Center(child: ServerIpVisibilityButton(serverId: 7)),
          ),
        ),
      ),
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ServerIpVisibilityButton)),
    );
    expect(container.read(serverIpVisibleProvider(7)), isFalse);

    await tester.tap(find.byType(ServerIpVisibilityButton));
    await tester.pump();
    expect(container.read(serverIpVisibleProvider(7)), isTrue);
  });
}
