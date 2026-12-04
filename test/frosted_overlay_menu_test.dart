import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/performance/performance_mode.dart';
import 'package:featherstack/presentation/common/components/frosted_overlay_menu.dart';

void main() {
  testWidgets('submenu expands inline and runs the child action', (
    tester,
  ) async {
    var parentTapped = false;
    var childTapped = false;

    await tester.pumpWidget(
      PerformanceModeScope(
        enabled: true,
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CupertinoPageScaffold(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 20, right: 12),
                child: FrostedOverlayMenuButton(
                  label: 'Menu',
                  items: [
                    FrostedMenuItem(
                      text: 'Parent',
                      action: () => parentTapped = true,
                      children: [
                        FrostedMenuItem(
                          text: 'Child',
                          action: () => childTapped = true,
                        ),
                      ],
                    ),
                    FrostedMenuItem(text: 'Other', action: () {}),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Parent'), findsOneWidget);
    expect(find.text('Child'), findsNothing);

    await tester.tap(find.text('Parent'));
    await tester.pumpAndSettle();
    expect(find.text('Child'), findsOneWidget);
    expect(find.text('Other'), findsOneWidget);

    await tester.tap(find.text('Child'));
    await tester.pumpAndSettle();
    expect(childTapped, isTrue);
    expect(parentTapped, isFalse);
    expect(find.text('Child'), findsNothing);
  });

  testWidgets('opens above when there is no room below the button', (
    tester,
  ) async {
    await tester.pumpWidget(
      PerformanceModeScope(
        enabled: true,
        child: CupertinoApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CupertinoPageScaffold(
            child: Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12, right: 12),
                child: FrostedOverlayMenuButton(
                  label: 'Menu',
                  items: [
                    FrostedMenuItem(text: 'First', action: () {}),
                    FrostedMenuItem(text: 'Second', action: () {}),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();

    final menuTop = tester.getTopLeft(find.text('Menu')).dy;
    final firstTop = tester.getTopLeft(find.text('First')).dy;
    expect(firstTop, lessThan(menuTop));
    expect(find.text('Second'), findsOneWidget);
  });
}
