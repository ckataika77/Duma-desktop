import 'dart:async';

import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/widgets/live.dart';
import 'package:duma_desktop/widgets/skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// Answers only once [gate] opens.
class SlowApi extends FakeApi {
  SlowApi([super.replies]);
  Completer<void> gate = Completer()..complete();

  @override
  Future<Map<String, dynamic>> send(String method, String path,
      {Map<String, dynamic>? body, String? token}) async {
    await gate.future;
    return super.send(method, path, body: body, token: token);
  }
}

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
  });

  for (final page in [
    'Overview',
    'Orders',
    'Payments',
    'Refunds',
    'Menu',
    'Branches',
    'Team',
    'Settings',
  ]) {
    testWidgets('$page shows a skeleton until it loads', (tester) async {
      final api = SlowApi({
        'GET restaurants/1/branches': {
          'data': [branch],
        },
      });
      final session =
          Session(api: api, store: MemoryStore({'token': 'token-1'}));
      await session.restore();
      api.gate = Completer();
      await tester.pumpWidget(SwivtDesktopApp(session: session));
      final nav = find.byKey(ValueKey('nav-$page'));
      await tester.scrollUntilVisible(nav, 100,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(nav);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(Skeleton), findsWidgets);

      api.gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
    });
  }

  for (final (workspace, page) in [
    ('operations', 'Overview'),
    ('operations', 'Restaurants'),
    ('operations', 'Applications'),
    ('operations', 'Delivery limits'),
    ('operations', 'Alerts'),
    ('operations', 'Unmatched money'),
    ('operations', 'Administrators'),
    ('operations', 'Lists'),
    ('work', 'Overview'),
    ('work', 'Members'),
  ]) {
    testWidgets('$workspace $page shows a skeleton until it loads',
        (tester) async {
      final api = SlowApi({
        'GET me': {
          'data': {
            ...FakeApi.user,
            'roles': ['admin'],
          },
        },
        'GET institutions': {
          'data': [
            {
              'id': 4,
              'name': 'Acme Malawi',
              'type': 'company',
              'status': 'active',
              'my_membership': {'id': 9, 'role': 'manager'},
            },
          ],
        },
      });
      final session = Session(
          api: api,
          store: MemoryStore({'token': 'token-1', 'workspace': workspace}));
      await session.restore();
      api.gate = Completer();
      await tester.pumpWidget(SwivtDesktopApp(session: session));
      final nav = find.byKey(ValueKey('nav-$page'));
      await tester.scrollUntilVisible(nav, 100,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(nav);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(Skeleton), findsWidgets);

      api.gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
    });
  }

  testWidgets('the sidebar and page wait for the restaurants', (tester) async {
    final api = SlowApi();
    final session = Session(api: api, store: MemoryStore({'token': 'token-1'}));
    api.gate = Completer();
    unawaited(session.restore());
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.pump(const Duration(milliseconds: 400));
    // The sidebar's restaurant, and the page.
    expect(find.byType(Skeleton), findsNWidgets(2));
    api.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('Basil & Bloom'), findsWidgets);
  });

  testWidgets('skeletons are as tall as the real thing', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            const Skeleton([SkeletonRows(count: 2, status: false)]),
            const RowsPanel(key: ValueKey('real'), rows: [
              LiveRow(title: 'Area 10', subtitle: 'Lilongwe'),
              LiveRow(title: 'Area 3', subtitle: 'Lilongwe'),
            ]),
            const Skeleton([SkeletonFigures(2)]),
            Figure('Branches', '2', 'shown to customers', () {}),
          ]),
        ),
      ),
    ));
    expect(tester.getSize(find.byType(SkeletonRows)).height,
        tester.getSize(find.byKey(const ValueKey('real'))).height);
    expect(tester.getSize(find.byType(SkeletonFigures)).height,
        tester.getSize(find.byType(Figure)).height);
  });
}
