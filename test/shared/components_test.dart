import 'package:duma_desktop/shared/widgets/data_table.dart';
import 'package:duma_desktop/shared/widgets/dialogs.dart';
import 'package:duma_desktop/shared/widgets/pagination.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:duma_desktop/shared/widgets/toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<BuildContext> pumpHost(WidgetTester tester, [Widget? child]) async {
  late BuildContext ctx;
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(builder: (c) {
        ctx = c;
        return child ?? const SizedBox();
      }),
    ),
  ));
  return ctx;
}

void main() {
  group('PageSlice', () {
    test('cuts pages and clamps out-of-range pages', () {
      final all = List.generate(25, (i) => i);
      final p3 = PageSlice.of(all, 3, 10);
      expect(p3.items, [20, 21, 22, 23, 24]);
      expect(p3.pageCount, 3);
      expect(PageSlice.of(all, 9, 10).page, 3);
      final empty = PageSlice.of(<int>[], 2, 10);
      expect((empty.page, empty.pageCount), (1, 1));
      expect(empty.items, isEmpty);
    });
  });

  testWidgets('Pagination disables the ends and reports the page',
      (tester) async {
    var page = 1;
    await pumpHost(
        tester,
        StatefulBuilder(
            builder: (_, set) => Pagination(
                page: page,
                pageCount: 2,
                total: 15,
                onPage: (p) => set(() => page = p))));
    expect(find.text('Page 1 of 2 · 15 items'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('page-previous')));
    expect(page, 1);
    await tester.tap(find.byKey(const ValueKey('page-next')));
    await tester.pump();
    expect(page, 2);
    expect(find.text('Page 2 of 2 · 15 items'), findsOneWidget);
  });

  testWidgets('DumaTable renders rows, taps and the empty state',
      (tester) async {
    String? tapped;
    await pumpHost(
        tester,
        DumaTable<String>(
          columns: [
            DumaColumn(label: 'Name', cell: (r) => DumaColumn.text(r)),
          ],
          rows: const ['Chambo', 'Nsima'],
          rowKey: (r) => ValueKey('row-$r'),
          onTap: (r) => tapped = r,
        ));
    expect(find.text('Name'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('row-Nsima')));
    expect(tapped, 'Nsima');

    await pumpHost(
        tester,
        DumaTable<String>(
          columns: [
            DumaColumn(label: 'Name', cell: (r) => DumaColumn.text(r)),
          ],
          rows: const [],
          empty: const Text('Nothing here'),
        ));
    expect(find.text('Nothing here'), findsOneWidget);
  });

  testWidgets('StatusBadge exposes its status to screen readers',
      (tester) async {
    await pumpHost(
        tester, const StatusBadge('Active', tone: BadgeTone.positive));
    expect(find.bySemanticsLabel('Status: Active'), findsOneWidget);
  });

  testWidgets('confirm dialog: cancel resolves false', (tester) async {
    final ctx = await pumpHost(tester);
    late Future<bool> result;
    result = showConfirmDialog(ctx, title: 'Remove?', message: 'Sure?');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-cancel')));
    await tester.pumpAndSettle();
    expect(await result, isFalse);
  });

  testWidgets('confirm dialog: a failing action stays open with the error',
      (tester) async {
    final ctx = await pumpHost(tester);
    var calls = 0;
    final result = showConfirmDialog(ctx,
        title: 'Remove member?',
        message: 'They lose access.',
        confirmLabel: 'Remove',
        destructive: true,
        onConfirm: () async {
          calls++;
          if (calls == 1) throw StateError('nope');
        },
        describeError: (_) => 'Could not remove them.');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Could not remove them.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-ok')));
    await tester.pumpAndSettle();
    expect(await result, isTrue);
    expect(find.text('Remove member?'), findsNothing);
  });

  testWidgets('toast replaces the previous one', (tester) async {
    final ctx = await pumpHost(tester);
    showToast(ctx, 'First');
    await tester.pump();
    showToast(ctx, 'Saved', tone: ToastTone.success);
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('First'), findsNothing);
  });
}
