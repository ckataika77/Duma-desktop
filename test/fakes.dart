import 'package:duma_desktop/data/api.dart';
import 'package:duma_desktop/data/session.dart';
import 'package:duma_desktop/data/session_store.dart';
import 'package:duma_desktop/main.dart';
import 'package:flutter_test/flutter_test.dart';

Json restaurant(int id, String name, {String role = 'owner'}) => {
      'id': id,
      'name': name,
      'status': 'active',
      'my_membership': {'role': role, 'branch_ids': <int>[]},
    };

const branch = {
  'id': 7,
  'name': 'Area 10',
  'address': 'Mwayi Avenue',
  'city': 'Lilongwe',
  'is_active': true,
  'has_coordinates': true,
};

/// Answers from [replies], keyed `METHOD path`: a map to return, or an error
/// to throw. Remembers what was sent.
class FakeApi extends Api {
  FakeApi([Map<String, Object> replies = const {}])
      : replies = {
          'GET me': {'data': user},
          'GET restaurants': {
            'data': [
              restaurant(1, 'Basil & Bloom'),
            ],
          },
          'GET restaurants/1': {'data': restaurant(1, 'Basil & Bloom')},
          'GET restaurants/2': {'data': restaurant(2, 'Lake Grill')},
          'POST auth/login': {
            'data': {
              'user': user,
              'token': {'access_token': 'token-1'},
            },
          },
          'POST auth/logout': <String, dynamic>{},
          ...replies,
        };

  static const user = {
    'id': 1,
    'name': 'Thandi Moyo',
    'email': 'thandi@example.com',
    'phone': null,
  };

  /// What the API says of an order no DumaBuy rider was asked for.
  static const noRider = {
    'status': 'not_requested',
    'requested_at': null,
    'closed_at': null,
    'rider': null,
    'earlier_offers': <Object>[],
  };

  final Map<String, Object> replies;
  final sent = <(String, Map<String, dynamic>?, String?)>[];

  @override
  Future<Map<String, dynamic>> send(String method, String path,
      {Map<String, dynamic>? body, String? token}) async {
    sent.add(('$method $path', body, token));
    if (method == 'GET' &&
        path.endsWith('/delivery') &&
        !replies.containsKey('GET $path')) {
      return {'data': noRider};
    }
    // A list or report no test cares about is empty.
    final reply = replies['$method $path'] ??
        (method == 'GET'
            ? {
                'data': path.contains(RegExp('payment-(summary|report)'))
                    ? {
                        'group_by': 'day',
                        for (final part in [
                          'payments',
                          'refunds',
                          'cash_collected',
                        ])
                          part: <Object>[],
                      }
                    : <Object>[],
              }
            : null)!;
    if (reply is Map) return reply.cast<String, dynamic>();
    throw reply;
  }

  /// Answered and remembered like the rest, with the fields as the body.
  @override
  Future<Map<String, dynamic>> upload(
          String path, String field, UploadFile file,
          {Map<String, String> fields = const {}, String? token}) =>
      send('POST', path, body: {...fields, field: file.name}, token: token);
}

class MemoryStore implements SessionStore {
  MemoryStore([this.values = const {}]);
  Map<String, String> values;

  @override
  Future<Map<String, String>> read() async => values;
  @override
  Future<void> write(Map<String, String> v) async => values = v;
  @override
  Future<void> clear() async => values = {};
}

/// The app, signed in as the owner of Basil & Bloom.
Future<void> pumpHub(WidgetTester tester) async {
  final session =
      Session(api: FakeApi(), store: MemoryStore({'token': 'token-1'}));
  await session.restore();
  await tester.pumpWidget(SwivtDesktopApp(session: session));
}
