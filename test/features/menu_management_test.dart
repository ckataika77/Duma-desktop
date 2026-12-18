import 'package:dio/dio.dart';
import 'package:duma_desktop/features/hub/hub_section.dart';
import 'package:duma_desktop/features/menu/image_picker.dart';
import 'package:duma_desktop/features/menu/menu_page.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_menu_backend.dart';
import '../support/fakes.dart';
import '../support/restaurant_fixtures.dart';

const _menuBase = 'restaurants/3/menu';

/// Pumps the hub on the Menu section, backed by [backend].
Future<FakeMenuBackend> _openMenu(
  WidgetTester tester, {
  String role = 'owner',
  List<String>? abilities,
  void Function(FakeMenuBackend backend)? seed,
  Future<PickedImage?> Function()? picker,
}) async {
  final api = restaurantApi(
      restaurants: [restaurantJson(role: role, abilities: abilities)]);
  final backend = FakeMenuBackend(api);
  seed?.call(backend);
  await pumpHub(tester, api: api, extraOverrides: [
    if (picker != null) imagePickerProvider.overrideWithValue(picker),
  ]);
  await tester.tap(find.byKey(const ValueKey(HubSection.menu)));
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.enterText(finder, text);
  await tester.pump();
}

String _field(WidgetTester tester, String key) => tester
    .widget<EditableText>(find.descendant(
        of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)))
    .controller
    .text;

void main() {
  group('categories', () {
    testWidgets('an empty menu starts with creating a category',
        (tester) async {
      final backend = await _openMenu(tester);
      expect(find.text('Start your menu with a category'), findsOneWidget);
      expect(find.byKey(const ValueKey('item-new')), findsNothing);

      await _tapKey(tester, 'first-category');
      await _type(tester, 'category-name', 'Grills');
      await _tapKey(tester, 'category-save');

      expect(backend.lastBody('POST $_menuBase/categories'),
          {'name': 'Grills', 'description': null, 'is_visible': true});
      expect(backend.categories.single['name'], 'Grills');
      // The page reloads: items can now be created.
      expect(find.text('No menu items yet'), findsOneWidget);
      expect(find.byKey(const ValueKey('item-new')), findsOneWidget);
    });

    testWidgets('edit with version, conflict notice, reload and save',
        (tester) async {
      late int id;
      final backend = await _openMenu(tester,
          seed: (b) => id = b.addCategory('Grills')['id'] as int);
      await tester.tap(find.byKey(const ValueKey(MenuTab.categories)));
      await tester.pumpAndSettle();

      // Someone else renames it while our editor is open.
      await _tapKey(tester, 'category-$id-edit');
      backend.categories.single
        ..['name'] = 'Braai'
        ..['version'] = 2;
      await _type(tester, 'category-name', 'Grill house');
      await _tapKey(tester, 'category-save');

      expect(backend.lastBody('PATCH $_menuBase/categories/$id')['version'], 1);
      expect(find.byKey(const ValueKey('conflict-notice')), findsOneWidget);
      expect(backend.categories.single['name'], 'Braai',
          reason: 'nothing was overwritten');

      await _tapKey(tester, 'conflict-reload');
      expect(_field(tester, 'category-name'), 'Braai');
      expect(find.byKey(const ValueKey('conflict-notice')), findsNothing);

      await _type(tester, 'category-name', 'Grill house');
      await _tapKey(tester, 'category-save');
      expect(backend.lastBody('PATCH $_menuBase/categories/$id')['version'], 2);
      expect(backend.categories.single['name'], 'Grill house');
      expect(find.text('Grill house'), findsOneWidget);
    });

    testWidgets('server validation errors show on the field', (tester) async {
      late int id;
      final backend = await _openMenu(tester,
          seed: (b) => id = b.addCategory('Grills')['id'] as int);
      backend.api.on(
          'PATCH $_menuBase/categories/$id',
          (_) => FakeReply.json(422, {
                'message': 'The name has already been taken.',
                'code': 'validation_failed',
                'errors': {
                  'name': ['The name has already been taken.']
                },
              }));
      await tester.tap(find.byKey(const ValueKey(MenuTab.categories)));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'category-$id-edit');
      await _type(tester, 'category-name', 'Drinks');
      await _tapKey(tester, 'category-save');

      expect(find.text('The name has already been taken.'), findsOneWidget);
      expect(find.byKey(const ValueKey('category-save')), findsOneWidget,
          reason: 'the dialog stays open');
    });

    testWidgets('reordering sends every category with its version',
        (tester) async {
      final backend = await _openMenu(tester, seed: (b) {
        b.addCategory('Grills');
        b.addCategory('Drinks');
      });
      final grills = backend.categories[0]['id'];
      final drinks = backend.categories[1]['id'];
      await tester.tap(find.byKey(const ValueKey(MenuTab.categories)));
      await tester.pumpAndSettle();

      await _tapKey(tester, 'category-$drinks-up');

      expect(backend.lastBody('POST $_menuBase/categories/reorder'), {
        'categories': [
          {'id': drinks, 'version': 1},
          {'id': grills, 'version': 1},
        ]
      });
      expect([for (final c in backend.categories) c['name']],
          ['Drinks', 'Grills']);
      final top = tester.getTopLeft(find.byKey(ValueKey('category-$drinks')));
      final below = tester.getTopLeft(find.byKey(ValueKey('category-$grills')));
      expect(top.dy, lessThan(below.dy));
    });

    testWidgets('a category with items cannot be deleted', (tester) async {
      late int id;
      final backend = await _openMenu(tester, seed: (b) {
        id = b.addCategory('Grills')['id'] as int;
        b.addItem(id, 'Chambo');
      });
      await tester.tap(find.byKey(const ValueKey(MenuTab.categories)));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'category-$id-delete');
      await _tapKey(tester, 'confirm-ok');

      expect(
          find.text(
              'Move or archive the items of this category before deleting it.'),
          findsOneWidget);
      expect(backend.categories, hasLength(1));
    });
  });

  group('items', () {
    testWidgets('creating a draft converts prices to minor units, then publish',
        (tester) async {
      final backend =
          await _openMenu(tester, seed: (b) => b.addCategory('Grills'));
      final categoryId = backend.categories.single['id'];

      await _tapKey(tester, 'item-new');
      await _type(tester, 'item-name', 'Nsima and chambo');
      await _type(tester, 'item-allergens', 'Contains fish');
      await _type(tester, 'price-row-0-price', '12,500.50');
      await _tapKey(tester, 'price-row-add');
      await _type(tester, 'price-row-1-name', 'Large');
      await _type(tester, 'price-row-1-price', '15000');
      await _tapKey(tester, 'item-save');

      expect(backend.lastBody('POST $_menuBase/items'), {
        'category_id': categoryId,
        'name': 'Nsima and chambo',
        'description': null,
        'allergen_info': 'Contains fish',
        'variants': [
          {
            'name': 'Regular',
            'description': null,
            'price_minor': 1250050,
            'is_default': true,
          },
          {
            'name': 'Large',
            'description': null,
            'price_minor': 1500000,
            'is_default': false,
          },
        ],
      });
      expect(find.textContaining('Draft created'), findsOneWidget);
      expect(tester.widget<StatusBadge>(find.byKey(const ValueKey('item-status'))).text, 'Draft');

      await _tapKey(tester, 'item-publish');
      final id = backend.items.single['id'];
      expect(backend.lastBody('POST $_menuBase/items/$id/publish'),
          {'version': 1});
      expect(backend.items.single['status'], 'published');
      expect(tester.widget<StatusBadge>(find.byKey(const ValueKey('item-status'))).text, 'Published');
    });

    testWidgets('price and name are validated before anything is sent',
        (tester) async {
      final backend =
          await _openMenu(tester, seed: (b) => b.addCategory('Grills'));
      await _tapKey(tester, 'item-new');
      await _type(tester, 'item-name', 'Chips');
      await _type(tester, 'price-row-0-price', '12.345');
      await _tapKey(tester, 'item-save');

      expect(find.text('Enter an amount like 12500 or 12500.50'),
          findsOneWidget);
      await _type(tester, 'price-row-0-price', '0');
      await _tapKey(tester, 'item-save');
      expect(find.text('Must be above 0'), findsOneWidget);
      expect(backend.api.sent('POST $_menuBase/items'), isEmpty);
    });

    testWidgets('editing saves only what changed, each with the latest version',
        (tester) async {
      late int itemId;
      late int drinks;
      final backend = await _openMenu(tester, seed: (b) {
        final grills = b.addCategory('Grills')['id'] as int;
        drinks = b.addCategory('Drinks')['id'] as int;
        itemId = b.addItem(grills, 'Mazoe', status: 'published')['id'] as int;
      });

      await tester.tap(find.byKey(ValueKey('menu-item-$itemId')));
      await tester.pumpAndSettle();
      await _type(tester, 'item-name', 'Mazoe orange');
      await _type(tester, 'price-row-0-price', '6000');
      await _tapKey(tester, 'item-category');
      await tester.tap(find.text('Drinks').last);
      await tester.pumpAndSettle();
      await _tapKey(tester, 'item-save');

      expect(backend.lastBody('PATCH $_menuBase/items/$itemId'), {
        'name': 'Mazoe orange',
        'description': null,
        'allergen_info': null,
        'version': 1,
      });
      expect(backend.lastBody('POST $_menuBase/items/$itemId/move'),
          {'version': 2, 'category_id': drinks});
      final variants = backend.lastBody('PUT $_menuBase/items/$itemId/variants');
      expect(variants['version'], 3);
      expect((variants['variants'] as List).single,
          containsPair('price_minor', 600000));
      expect((variants['variants'] as List).single, contains('id'),
          reason: 'existing variants keep their id');
      expect(backend.items.single['version'], 4);
      expect(find.text('Mazoe orange'), findsOneWidget);
    });

    testWidgets('a stale item is reloaded for review, never overwritten',
        (tester) async {
      late int itemId;
      final backend = await _openMenu(tester, seed: (b) {
        itemId = b.addItem(b.addCategory('Grills')['id'] as int, 'Goat stew')['id']
            as int;
      });
      await tester.tap(find.byKey(ValueKey('menu-item-$itemId')));
      await tester.pumpAndSettle();

      backend.items.single
        ..['name'] = 'Goat curry'
        ..['version'] = 5;
      await _type(tester, 'item-name', 'Spicy goat stew');
      await _tapKey(tester, 'item-save');

      expect(find.byKey(const ValueKey('conflict-notice')), findsOneWidget);
      expect(backend.items.single['name'], 'Goat curry');

      await _tapKey(tester, 'conflict-reload');
      expect(_field(tester, 'item-name'), 'Goat curry');
      expect(find.textContaining('Loaded the latest version'), findsOneWidget);

      await _type(tester, 'item-name', 'Spicy goat stew');
      await _tapKey(tester, 'item-save');
      expect(backend.lastBody('PATCH $_menuBase/items/$itemId')['version'], 5);
      expect(backend.items.single['name'], 'Spicy goat stew');
    });

    testWidgets('only drafts can be deleted; published items are archived',
        (tester) async {
      late int draft;
      late int live;
      final backend = await _openMenu(tester, seed: (b) {
        final c = b.addCategory('Grills')['id'] as int;
        draft = b.addItem(c, 'Draft dish')['id'] as int;
        live = b.addItem(c, 'Live dish', status: 'published')['id'] as int;
      });

      await tester.tap(find.byKey(ValueKey('menu-item-$live')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('item-delete')), findsNothing);
      await _tapKey(tester, 'item-archive');
      expect(backend.items.last['status'], 'archived');
      await tester.tapAt(const Offset(5, 5)); // close the dialog
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(ValueKey('menu-item-$draft')));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'item-delete');
      await _tapKey(tester, 'confirm-ok');
      expect(backend.api.sent('DELETE $_menuBase/items/$draft'), hasLength(1));
      expect(backend.items.map((i) => i['id']), [live]);
      expect(find.text('Draft dish'), findsNothing);
    });
  });

  group('images', () {
    PickedImage png(int size) => PickedImage(
        bytes: List.filled(size, 1), name: 'chambo.png', mimeType: 'image/png');

    testWidgets('uploads as multipart with the version, then previews',
        (tester) async {
      late int itemId;
      final backend = await _openMenu(tester,
          picker: () async => png(2048),
          seed: (b) => itemId =
              b.addItem(b.addCategory('Grills')['id'] as int, 'Chambo')['id']
                  as int);
      await tester.tap(find.byKey(ValueKey('menu-item-$itemId')));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'image-upload');

      final request =
          backend.api.sent('POST $_menuBase/items/$itemId/image').single;
      final form = request.data as FormData;
      expect(form.fields.single.key, 'version');
      expect(form.fields.single.value, '1');
      expect(form.files.single.key, 'image');
      expect(form.files.single.value.filename, 'chambo.png');
      expect(form.files.single.value.contentType.toString(), 'image/png');
      // The protected preview is fetched with the session's bearer token.
      final preview =
          backend.api.sent('GET $_menuBase/items/$itemId/image').single;
      expect(preview.headers['Authorization'], startsWith('Bearer '));
      expect(find.byKey(const ValueKey('image-remove')), findsOneWidget);

      await _tapKey(tester, 'image-remove');
      await _tapKey(tester, 'confirm-ok');
      expect(backend.lastBody('DELETE $_menuBase/items/$itemId/image'),
          {'version': 2});
      expect(backend.items.single['image'], isNull);
    });

    testWidgets('files over 5 MB are refused before uploading', (tester) async {
      late int itemId;
      final backend = await _openMenu(tester,
          picker: () async => png(maxImageBytes + 1),
          seed: (b) => itemId =
              b.addItem(b.addCategory('Grills')['id'] as int, 'Chambo')['id']
                  as int);
      await tester.tap(find.byKey(ValueKey('menu-item-$itemId')));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'image-upload');

      expect(find.textContaining('larger than 5 MB'), findsOneWidget);
      expect(backend.api.sent('POST $_menuBase/items/$itemId/image'), isEmpty);
    });

    test('only JPEG, PNG and WebP are accepted', () {
      expect(imageMimeType('a.JPG'), 'image/jpeg');
      expect(imageMimeType('a.webp'), 'image/webp');
      expect(imageMimeType('a.gif'), isNull);
      expect(imageMimeType('noext'), isNull);
    });
  });

  group('modifier groups', () {
    testWidgets('create a group, then offer it on an item', (tester) async {
      late int itemId;
      final backend = await _openMenu(tester,
          seed: (b) => itemId =
              b.addItem(b.addCategory('Grills')['id'] as int, 'Chicken')['id']
                  as int);
      await tester.tap(find.byKey(const ValueKey(MenuTab.modifiers)));
      await tester.pumpAndSettle();
      expect(find.text('No modifier groups yet.'), findsOneWidget);

      await _tapKey(tester, 'group-new');
      await _type(tester, 'group-name', 'Sauces');
      await _type(tester, 'price-row-0-name', 'Peri-peri');
      await _tapKey(tester, 'price-row-add');
      await _type(tester, 'price-row-1-name', 'Garlic');
      await _type(tester, 'price-row-1-price', '500');
      await _type(tester, 'group-max', '2');
      await _tapKey(tester, 'group-save');

      expect(backend.lastBody('POST $_menuBase/modifier-groups'), {
        'name': 'Sauces',
        'description': null,
        'min_selections': 0,
        'max_selections': 2,
        'options': [
          {'name': 'Peri-peri', 'price_minor': 0},
          {'name': 'Garlic', 'price_minor': 50000},
        ],
      });
      expect(find.text('Sauces'), findsOneWidget);
      final groupId = backend.groups.single['id'];

      await tester.tap(find.byKey(const ValueKey(MenuTab.items)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('menu-item-$itemId')));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'item-group-$groupId');
      await _tapKey(tester, 'item-save');

      expect(backend.lastBody('PUT $_menuBase/items/$itemId/modifier-groups'),
          {'version': 1, 'modifier_group_ids': [groupId]});
      expect(backend.itemGroups[itemId], [groupId]);
    });

    testWidgets('a maximum above the number of options is refused',
        (tester) async {
      final backend = await _openMenu(tester);
      await tester.tap(find.byKey(const ValueKey(MenuTab.modifiers)));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'group-new');
      await _type(tester, 'group-name', 'Sauces');
      await _type(tester, 'price-row-0-name', 'Peri-peri');
      await _type(tester, 'group-max', '3');
      await _tapKey(tester, 'group-save');

      expect(find.text('Maximum cannot exceed the number of options'),
          findsWidgets);
      expect(backend.api.sent('POST $_menuBase/modifier-groups'), isEmpty);
    });
  });

  group('roles', () {
    testWidgets('kitchen staff see the menu but get no editing controls',
        (tester) async {
      late int itemId;
      final backend = await _openMenu(tester,
          role: 'kitchen',
          seed: (b) => itemId =
              b.addItem(b.addCategory('Grills')['id'] as int, 'Chambo')['id']
                  as int);
      expect(find.text('Chambo'), findsOneWidget);
      expect(find.byKey(const ValueKey('item-new')), findsNothing);

      await tester.tap(find.byKey(ValueKey('menu-item-$itemId')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('item-save')), findsNothing);

      await tester.tap(find.byKey(const ValueKey(MenuTab.categories)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('category-new')), findsNothing);
      expect(backend.api.requests.where((r) => r.method != 'GET'), isEmpty);
    });

    testWidgets('a refusal from the backend is shown, not hidden',
        (tester) async {
      // The abilities say manage_menu but the backend still refuses: the
      // backend is the authority.
      final backend = await _openMenu(tester,
          role: 'manager', seed: (b) => b.addCategory('Grills'));
      backend.api.on(
          'POST $_menuBase/items',
          (_) => FakeReply.json(
              403, envelope('forbidden', 'This action is unauthorized.')));
      await _tapKey(tester, 'item-new');
      await _type(tester, 'item-name', 'Chips');
      await _type(tester, 'price-row-0-price', '3000');
      await _tapKey(tester, 'item-save');

      expect(find.text('Your role in this restaurant does not allow this.'),
          findsOneWidget);
    });
  });
}
