import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  const toggle = ValueKey('toggle-sidebar');
  const orders = ValueKey('nav-Orders');

  Future<void> open(WidgetTester tester, MemoryStore store) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = Session(api: FakeApi(), store: store);
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(key: UniqueKey(), session: session));
    await tester.pumpAndSettle();
  }

  Finder name(String text) =>
      find.descendant(of: find.byKey(orders), matching: find.text(text));

  testWidgets('the sidebar shrinks to icons that still work, and stays so',
      (tester) async {
    final store = MemoryStore({'token': 'token-1'});
    await open(tester, store);
    final icon =
        find.descendant(of: find.byKey(orders), matching: find.byType(Icon));
    final before = tester.getCenter(icon);
    expect(name('Orders'), findsOneWidget);

    await tester.tap(find.byKey(toggle));
    await tester.pumpAndSettle();
    expect(name('Orders'), findsNothing);
    expect(find.byTooltip('Orders'), findsOneWidget);
    expect(tester.getCenter(icon).dx, before.dx);

    await tester.tap(find.byKey(orders));
    await tester.pumpAndSettle();
    expect(find.text('New and past orders at the branch you work at'),
        findsOneWidget);

    // The last one fits without scrolling.
    await tester.tap(find.byKey(const ValueKey('nav-Coming soon')));
    await tester.pumpAndSettle();
    expect(find.text('Payouts'), findsOneWidget);

    // After closing and opening the app.
    await open(tester, store);
    expect(name('Orders'), findsNothing);
  });

  testWidgets('Ctrl+B does the same, but not behind a dialog', (tester) async {
    await open(tester, MemoryStore({'token': 'token-1'}));
    Future<void> press() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    await press();
    expect(name('Orders'), findsNothing);
    await press();
    expect(name('Orders'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sign-out')));
    await tester.pumpAndSettle();
    await press();
    expect(name('Orders'), findsOneWidget);
  });
}
