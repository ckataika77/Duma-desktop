import 'package:duma_desktop/data/api.dart';
import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/main.dart';
import 'package:duma_desktop/screens/workspaces.dart';
import 'package:duma_desktop/widgets/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
  });

  Future<(FakeApi, Session)> open(WidgetTester tester,
      {List<String> roles = const ['customer'],
      bool owner = false,
      String? work,
      Map<String, Object> replies = const {},
      Map<String, String> saved = const {}}) async {
    final api = FakeApi({
      'GET me': {
        'data': {...FakeApi.user, 'roles': roles},
      },
      if (!owner) 'GET restaurants': {'data': <Object>[]},
      if (work != null)
        'GET institutions': {
          'data': [
            {
              'id': 4,
              'name': 'Acme Malawi',
              'type': 'company',
              'status': 'active',
              'my_membership': {'id': 9, 'role': work},
            },
          ],
        },
      ...replies,
    });
    final session =
        Session(api: api, store: MemoryStore({'token': 't', ...saved}));
    await session.restore();
    await tester.pumpWidget(SwivtDesktopApp(session: session));
    await tester.pumpAndSettle();
    return (api, session);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder nav(String name) => find.byKey(ValueKey('nav-$name'));

  testWidgets('each account only has its own workspaces', (tester) async {
    for (final (roles, owner, work, expected) in [
      (['customer'], false, null, [Workspace.restaurant]),
      (['customer'], true, null, [Workspace.restaurant]),
      (['admin'], false, null, [Workspace.operations]),
      (['customer'], false, 'member', [Workspace.work]),
      (['caterer'], false, null, [Workspace.catering]),
      (
        ['admin'],
        true,
        'manager',
        [Workspace.restaurant, Workspace.operations, Workspace.work]
      ),
    ]) {
      final (_, session) =
          await open(tester, roles: roles, owner: owner, work: work);
      expect(session.workspaces, expected);
      expect(session.workspace, expected.first);
      expect(find.byTooltip('Switch workspace'),
          expected.length > 1 ? findsOneWidget : findsNothing);
      expect(nav('Applications'),
          session.workspace == Workspace.operations ? findsOne : findsNothing);
    }
  });

  testWidgets('a saved workspace the account has lost is not opened',
      (tester) async {
    final (_, session) =
        await open(tester, owner: true, saved: {'workspace': 'operations'});
    expect(session.workspace, Workspace.restaurant);
    expect(nav('Applications'), findsNothing);
  });

  testWidgets('switching workspace changes the sidebar and is remembered',
      (tester) async {
    final (_, session) = await open(tester, roles: ['admin'], owner: true);
    await tap(tester, nav('Menu'));
    await tap(tester, find.byTooltip('Switch workspace'));
    await tap(tester, find.text('Operations').last);
    expect(find.text('DumaBuy operations'), findsOneWidget);
    expect(nav('Menu'), findsNothing);
    expect((session.store as MemoryStore).values['workspace'], 'operations');
  });

  testWidgets('every section of every workspace opens', (tester) async {
    for (final (workspace, roles, work) in [
      (Workspace.operations, ['admin'], null),
      (Workspace.work, ['customer'], 'manager'),
      (Workspace.work, ['customer'], 'member'),
      (Workspace.catering, ['caterer'], null),
    ]) {
      await open(tester, roles: roles, work: work);
      final links = [for (final (_, all) in sections[workspace]!) ...all];
      final works = links.where((l) => l.soon == null);
      for (final link in works) {
        await tap(tester, nav(link.name));
        expect(tester.takeException(), isNull, reason: link.name);
      }
      if (works.isEmpty) {
        // Nothing works here yet, so the page itself says so.
        await tap(tester, nav(links.first.name));
        expect(find.text(links.first.soon!.$1), findsOneWidget);
      } else {
        await tap(tester, nav('Coming soon'));
        for (final link in links.where((l) => l.soon != null)) {
          expect(find.text(link.soon!.$2), findsOneWidget);
        }
      }
      await tap(tester, nav('Settings'));
      await tap(tester, find.byKey(const ValueKey('tab-Restaurants')));
      expect(find.text('Join with a code'), findsOneWidget);
    }
  });

  testWidgets('an administrator suspends a restaurant with a reason',
      (tester) async {
    final kfc = {
      'id': 8,
      'name': 'KFC',
      'status': 'active',
      'branch_count': 1,
    };
    final (api, _) = await open(tester, roles: ['admin'], replies: {
      'GET admin/restaurants?per_page=25&page=1': {
        'data': [kfc],
        'meta': {'last_page': 1, 'total': 1},
      },
      'GET admin/restaurants/8': {'data': kfc},
      'PATCH admin/restaurants/8/status':
          const ApiException(403, 'You can’t do that.'),
    });
    await tap(tester, nav('Restaurants'));
    await tap(tester, find.text('KFC'));
    await tap(tester, find.text('Suspend'));
    await tester.enterText(find.byType(TextFormField).last, 'Unpaid fees');
    await tap(tester, find.widgetWithText(FormSubmit, 'Suspend'));
    expect(find.text('You can’t do that.'), findsOneWidget);

    api.replies['PATCH admin/restaurants/8/status'] = <String, dynamic>{};
    await tap(tester, find.widgetWithText(FormSubmit, 'Suspend'));
    expect(find.byType(FormSubmit), findsNothing);
    expect(
        api.sent
            .lastWhere((s) => s.$1 == 'PATCH admin/restaurants/8/status')
            .$2,
        {'status': 'suspended', 'reason': 'Unpaid fees'});
  });

  testWidgets('an administrator adds a restaurant and changes its owners',
      (tester) async {
    final grill = {
      'id': 9,
      'name': 'Lake Grill',
      'status': 'active',
      'business_structure': null,
      'owners': [
        {'membership_id': 31, 'user_id': 5, 'name': 'Chikondi Banda'},
      ],
    };
    final (api, _) = await open(tester, roles: ['admin'], replies: {
      'POST admin/restaurants': {'data': grill},
      'GET admin/restaurants/9': {'data': grill},
      'GET admin/business-structures': {
        'data': [
          {'id': 2, 'name': 'Sole trader', 'is_active': true},
          {'id': 3, 'name': 'Old kind', 'is_active': false},
          {'id': 4, 'name': 'Company', 'is_active': true},
        ],
      },
      'POST admin/restaurants/9/owners': <String, dynamic>{},
      'PATCH admin/restaurants/9/business-structure': <String, dynamic>{},
      'DELETE admin/restaurants/9/members/31':
          const ApiException(422, 'A restaurant must keep at least one owner.'),
    });
    Object? sent(String key) => api.sent.lastWhere((s) => s.$1 == key).$2;
    Finder input(String label) => find.descendant(
        of: find.widgetWithText(SwivtInput, label),
        matching: find.byType(TextFormField));

    await tap(tester, nav('Restaurants'));
    await tap(tester, find.text('Add restaurant'));
    await tester.enterText(input('Restaurant name'), 'Lake Grill');
    await tester.enterText(input('Owner’s account number'), '5');
    await tap(tester, find.widgetWithText(FormSubmit, 'Add restaurant'));
    expect(sent('POST admin/restaurants'), {
      'name': 'Lake Grill',
      'phone': null,
      'email': null,
      'owner_user_id': 5,
    });
    expect(find.text('Chikondi Banda'), findsOneWidget);

    await tap(tester, find.text('Add owner'));
    await tester.enterText(input('Account number'), '12');
    await tap(tester, find.widgetWithText(FormSubmit, 'Make them an owner'));
    expect(sent('POST admin/restaurants/9/owners'), {'user_id': 12});

    await tap(tester, find.text('Change'));
    await tap(tester, find.text('Sole trader'));
    expect(find.text('Old kind'), findsNothing);
    await tap(tester, find.text('Company').last);
    await tap(tester, find.widgetWithText(FormSubmit, 'Save'));
    expect(sent('PATCH admin/restaurants/9/business-structure'),
        {'business_structure_id': 4});

    await tap(tester, find.text('Remove'));
    await tap(tester, find.text('Remove').last);
    expect(find.text('A restaurant must keep at least one owner.'),
        findsOneWidget);
  });

  testWidgets('an administrator adds an institution and changes it',
      (tester) async {
    Json acme(String status, bool exclusive) => {
          'data': {
            'id': 4,
            'name': 'Acme Malawi',
            'type': 'company',
            'status': status,
            'exclusive_membership': exclusive,
          },
        };
    final (api, _) = await open(tester, roles: ['admin'], replies: {
      'POST admin/institutions': acme('active', false),
      'PATCH admin/institutions/4/status': acme('suspended', false),
      'PATCH admin/institutions/4/exclusivity': acme('suspended', true),
      'POST admin/institutions/4/managers': <String, dynamic>{},
      'DELETE admin/institutions/4/members/77': <String, dynamic>{},
    });
    Object? sent(String key) => api.sent.lastWhere((s) => s.$1 == key).$2;
    Finder input(String label) => find.descendant(
        of: find.widgetWithText(SwivtInput, label),
        matching: find.byType(TextFormField));

    await tap(tester, nav('Institutions'));
    await tap(tester, find.text('Add institution'));
    await tester.enterText(input('Name'), 'Acme Malawi');
    await tester.enterText(input('Manager’s account number'), '5');
    await tap(tester, find.widgetWithText(FormSubmit, 'Add institution'));
    expect(sent('POST admin/institutions'), {
      'name': 'Acme Malawi',
      'type': null,
      'exclusive_membership': false,
      'manager_user_id': 5,
    });
    expect(find.text('Acme Malawi'), findsOneWidget);
    expect(find.text('Activate'), findsNothing);

    await tap(tester, find.text('Suspend'));
    await tap(tester, find.widgetWithText(FormSubmit, 'Suspend'));
    expect(sent('PATCH admin/institutions/4/status'),
        {'status': 'suspended', 'reason': null});
    expect(find.text('Activate'), findsOneWidget);

    await tap(tester, find.text('Make exclusive'));
    await tap(tester, find.text('Change it'));
    expect(find.text('Make open'), findsOneWidget);

    await tap(tester, find.text('Add manager'));
    await tester.enterText(input('Account number'), '12');
    await tap(tester, find.widgetWithText(FormSubmit, 'Make them a manager'));
    expect(sent('POST admin/institutions/4/managers'), {'user_id': 12});

    await tap(tester, find.text('Remove member'));
    await tester.enterText(input('Membership number'), '77');
    await tap(tester, find.widgetWithText(FormSubmit, 'Remove member'));
    await tap(tester, find.text('Remove'));
    expect(api.sent.map((s) => s.$1),
        contains('DELETE admin/institutions/4/members/77'));
  });

  testWidgets('a taken phone number can be claimed', (tester) async {
    final (api, _) = await open(tester, owner: true, replies: {
      'POST me/phone/change':
          const ApiException(422, 'The phone has already been taken.'),
      'POST me/phone/claim': <String, dynamic>{},
      'POST me/phone/claim/verify': {
        'data': {...FakeApi.user, 'phone': '+265991234567'},
      },
    });
    Finder input(String label) => find.descendant(
        of: find.widgetWithText(SwivtInput, label),
        matching: find.byType(TextFormField));
    await tap(tester, nav('Settings'));
    await tap(tester, find.byKey(const ValueKey('tab-Account')));
    await tap(tester, find.text('Add'));
    await tester.enterText(input('New phone number'), '0991234567');
    await tester.enterText(input('Your password'), 'secret123');
    await tap(tester, find.widgetWithText(FormSubmit, 'Send code'));
    await tap(tester, find.text('It’s mine, send a code'));
    expect(api.sent.last.$2, {
      'phone': '0991234567',
      'phone_country': 'MW',
      'current_password': 'secret123',
    });
    await tester.enterText(input('6-digit code'), '123456');
    await tap(tester, find.widgetWithText(FormSubmit, 'Confirm'));
    expect(find.text('+265991234567'), findsOneWidget);
  });

  testWidgets('a manager invites someone to the institution', (tester) async {
    final (api, _) = await open(tester, work: 'manager', replies: {
      'POST institutions/4/invitations': <String, dynamic>{},
    });
    await tap(tester, nav('Members'));
    await tap(tester, find.text('Invite'));
    expect(find.text('Branches'), findsNothing);
    await tester.enterText(
        find.byType(TextFormField).first, 'new@example.com');
    await tap(tester, find.widgetWithText(FormSubmit, 'Send invitation'));
    expect(
        api.sent
            .lastWhere((s) => s.$1 == 'POST institutions/4/invitations')
            .$2,
        {'channel': 'email', 'target': 'new@example.com', 'role': 'member'});
    expect(api.sent.map((s) => s.$1), isNot(contains('GET institutions/4/branches')));
  });
}
