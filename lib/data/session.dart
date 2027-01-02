import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'session_store.dart';

/// What a member may do, with the API's names for it in RestaurantRole. This
/// only decides what the app offers; the API checks every request itself.
enum Can {
  editProfile({'update_profile'}),
  manageBranches({'manage_branches'}),
  manageStaff({'manage_staff'}),
  manageMenu({'manage_menu'}),
  pause({'pause_order_intake'}),
  stock({'manage_menu_availability'}),
  orders({'manage_orders', 'prepare_orders', 'dispatch_orders'}),

  /// Accept, reject and cancel orders, and hand over pickups.
  manageOrders({'manage_orders'}),
  prepareOrders({'prepare_orders'}),

  /// Send deliveries out and say how they ended.
  dispatchOrders({'dispatch_orders'}),
  recordCash({'record_cash_collections'}),
  reverseCash({'reverse_cash_collections'}),
  decideRefunds({'decide_refunds'}),
  finance({'view_finance'}),
  manageCoupons({'manage_coupons'}),
  manageImages({'manage_images'}),
  answerReviews({'answer_reviews'});

  const Can(this.names);

  /// Any one of these is enough.
  final Set<String> names;
}

/// What each role but the owner may do, as RestaurantRole::ABILITIES has it. An
/// owner may do everything.
const _roleAbilities = {
  'manager': {
    'manage_branches', 'manage_staff', 'manage_menu', 'manage_orders', //
    'prepare_orders', 'dispatch_orders', 'pause_order_intake',
    'manage_menu_availability', 'record_cash_collections',
    'reverse_cash_collections', 'manage_coupons', 'answer_reviews',
    'manage_images',
  },
  'cashier': {
    'manage_orders', 'pause_order_intake', 'manage_menu_availability', //
    'record_cash_collections',
  },
  'kitchen': {'prepare_orders', 'manage_menu_availability'},
  'dispatcher': {'dispatch_orders', 'record_cash_collections'},
};

/// A restaurant the signed-in user belongs to.
class MyRestaurant {
  MyRestaurant.fromApi(Json j)
      : id = j['id'] as int,
        name = j['name'] as String,
        status = j['status'] as String,
        role = (j['my_membership'] as Map?)?['role'] as String? ?? '',
        _abilities = ((j['my_membership'] as Map?)?['abilities'] as List?)
            ?.cast<String>()
            .toSet(),
        allBranches =
            ((j['my_membership'] as Map?)?['branch_ids'] as List? ?? const [])
                .isEmpty;

  final int id;
  final String name;
  final String status;
  final String role;

  /// From the API when it sends them, which it doesn't yet. Until then they
  /// follow from the role.
  final Set<String>? _abilities;

  /// Whether the user covers every branch, rather than some of them.
  final bool allBranches;

  bool can(Can ability) =>
      _abilities?.any(ability.names.contains) ??
      (role == 'owner' ||
          (_roleAbilities[role] ?? const {}).any(ability.names.contains));

  /// The shared menu belongs to every branch, so it needs all of them.
  bool get canEditMenu =>
      role == 'owner' || (can(Can.manageMenu) && allBranches);

  /// A coupon holds at every branch, so it needs all of them too.
  bool get canManageCoupons =>
      role == 'owner' || (can(Can.manageCoupons) && allBranches);

  /// The logo and cover show at every branch, so they need all of them too.
  bool get canEditImages =>
      role == 'owner' || (can(Can.manageImages) && allBranches);

  /// The roles this user may give to or take from others.
  List<String> get manageableRoles => switch (role) {
        'owner' => const [
            'owner',
            'manager',
            'cashier',
            'kitchen',
            'dispatcher'
          ],
        'manager' => const ['cashier', 'kitchen', 'dispatcher'],
        _ => const [],
      };
}

/// A company or school the signed-in user belongs to.
class MyInstitution {
  MyInstitution.fromApi(Json j)
      : id = j['id'] as int,
        name = j['name'] as String,
        type = j['type'] as String? ?? '',
        status = j['status'] as String,
        role = (j['my_membership'] as Map?)?['role'] as String? ?? '';

  final int id;
  final String name;
  final String type;
  final String status;
  final String role;

  bool get manages => role == 'manager';

  /// The roles this user may give to or take from others.
  List<String> get manageableRoles =>
      manages ? const ['member', 'manager'] : const [];
}

/// The parts of the app. Each is offered only to the people it is for, and the
/// API still checks every request.
enum Workspace {
  restaurant('Restaurant Hub'),
  operations('Operations'),
  work('Work'),
  catering('Catering');

  const Workspace(this.label);
  final String label;
}

/// Who is signed in, and what they belong to.
class Session extends ChangeNotifier {
  Session({this.api = const Api(), SessionStore? store})
      : store = store ?? WindowsSessionStore();

  final Api api;
  final SessionStore store;

  String? _token;
  int? _restaurantId;

  /// Whether the saved session has been looked up yet.
  bool ready = false;
  bool get signedIn => _token != null;
  String name = '';

  /// The account's email, or its phone number when it has none.
  String contact = '';

  /// The account as the API gave it, or empty until it has been read.
  Json user = const {};

  /// Null until they have been read.
  List<MyRestaurant>? restaurants;

  /// Null until they have been read.
  List<MyInstitution>? institutions;
  int? _institutionId;

  /// The institution being worked in: the one chosen last, or the first.
  MyInstitution? get institution {
    final all = institutions ?? const [];
    return all.where((i) => i.id == _institutionId).firstOrNull ??
        all.firstOrNull;
  }

  Future<void> chooseInstitution(int id) async {
    _institutionId = id;
    notifyListeners();
    await _save();
  }

  Workspace? _workspace;

  /// The workspaces this user has. Someone with no other one gets the
  /// Restaurant Hub, where they can apply or join with a code.
  List<Workspace> get workspaces {
    final roles = (user['roles'] as List? ?? const []).cast<String>();
    final others = [
      if (roles.contains('admin')) Workspace.operations,
      if (institutions?.isNotEmpty ?? false) Workspace.work,
      if (roles.contains('caterer')) Workspace.catering,
    ];
    return [
      if (others.isEmpty || (restaurants?.isNotEmpty ?? false))
        Workspace.restaurant,
      ...others,
    ];
  }

  /// The one that is open. Until the API has said what the user has, the one
  /// open last time.
  Workspace get workspace {
    final last = _workspace;
    final mine = workspaces;
    return last != null && (restaurants == null || mine.contains(last))
        ? last
        : mine.first;
  }

  Future<void> openWorkspace(Workspace workspace) async {
    _workspace = workspace;
    notifyListeners();
    await _save();
  }

  /// The restaurant being worked on: the one chosen last, or the first.
  MyRestaurant? get restaurant {
    final all = restaurants ?? const [];
    return all.where((r) => r.id == _restaurantId).firstOrNull ??
        all.firstOrNull;
  }

  Future<void> choose(int restaurantId) async {
    _restaurantId = restaurantId;
    branches = null;
    notifyListeners();
    await _save();
    await loadBranches();
  }

  /// The branches of [restaurant] this user may work at, or null until they
  /// have been read.
  List<Json>? branches;

  /// Why [branches] could not be read, if the last try failed.
  String? branchesError;

  /// The branch chosen last in each restaurant.
  Map<int, int> _branchIds = {};

  /// Where a restaurant opens until a branch is chosen.
  static const homeCity = 'blantyre';

  /// The branch being worked at: the one chosen last, or else the first that
  /// is open to customers, in [homeCity] if there is one.
  Json? get branch {
    final all = branches ?? const [];
    final active = all.where((b) => b['is_active'] == true);
    return all
            .where((b) => b['id'] == _branchIds[restaurant?.id])
            .firstOrNull ??
        active
            .where((b) => '${b['city']}'.trim().toLowerCase() == homeCity)
            .firstOrNull ??
        active.firstOrNull ??
        all.firstOrNull;
  }

  Future<void> chooseBranch(int id) async {
    final restaurantId = restaurant?.id;
    if (restaurantId == null) return;
    _branchIds = {..._branchIds, restaurantId: id};
    notifyListeners();
    await _save();
  }

  /// Reads [branches] again and gives them. Throws what [Api.send] throws.
  Future<List<Json>> fetchBranches() async {
    final id = restaurant?.id;
    final read = id == null
        ? const <Json>[]
        : await list('restaurants/$id/branches');
    // Signed out, or at another restaurant, meanwhile.
    if (restaurant?.id == id) {
      branches = read;
      branchesError = null;
      notifyListeners();
    }
    return read;
  }

  /// [fetchBranches], keeping a failure in [branchesError].
  Future<void> loadBranches() async {
    final id = restaurant?.id;
    try {
      await fetchBranches();
    } catch (e) {
      if (!signedIn || restaurant?.id != id) return;
      branchesError = apiErrorText(e);
      notifyListeners();
    }
  }

  /// Why the API ended the last session, for the sign-in screen.
  String? notice;

  /// Why [restaurants] could not be read, if the last try failed.
  String? restaurantsError;

  /// Whether the sidebar is only icons.
  bool smallSidebar = false;

  void toggleSidebar() {
    smallSidebar = !smallSidebar;
    notifyListeners();
    _save();
  }

  /// Restores the last session. It opens at once on the saved details, and the
  /// API is asked in the background whether it still stands.
  Future<void> restore() async {
    try {
      final saved = await store.read();
      _token = saved['token'];
      name = saved['name'] ?? '';
      contact = saved['contact'] ?? '';
      smallSidebar = saved['sidebar'] == 'small';
      _restaurantId = int.tryParse(saved['restaurant'] ?? '');
      _institutionId = int.tryParse(saved['institution'] ?? '');
      _workspace = Workspace.values
          .where((w) => w.name == saved['workspace'])
          .firstOrNull;
      _branchIds = {
        for (final MapEntry(:key, :value)
            in (jsonDecode(saved['branches'] ?? '{}') as Map).entries)
          int.parse(key as String): value as int,
      };
    } catch (e) {
      debugPrint('Session read failed: $e');
    }
    ready = true;
    notifyListeners();
    await refresh();
  }

  /// Re-reads the user and what they belong to. Signs out if the API has ended
  /// the session; offline, what is on screen stays.
  Future<void> refresh() async {
    final token = _token;
    if (token == null) return;
    restaurantsError = null;
    notifyListeners();
    try {
      final [me, mine, work] = await Future.wait([
        api.send('GET', 'me', token: token),
        api.send('GET', 'restaurants', token: token),
        api.send('GET', 'institutions', token: token),
      ]);
      // Signed out, or in as someone else, meanwhile.
      if (_token != token) return;
      _applyUser(me['data'] as Json);
      restaurants = [
        for (final r in mine['data'] as List)
          MyRestaurant.fromApi(r as Json),
      ];
      institutions = [
        for (final i in work['data'] as List) MyInstitution.fromApi(i as Json),
      ];
      notifyListeners();
      await _save();
      await loadBranches();
    } catch (e) {
      if (_token != token) return;
      if (e is ApiException && e.endsSession) return _forget(_ended(e));
      restaurantsError = apiErrorText(e);
      notifyListeners();
    }
  }

  /// Calls the API as the signed-in user. Throws what [Api.send] throws, and
  /// signs out here if the API has ended the session.
  Future<Json> call(String method, String path, [Json? body]) =>
      _asUser((token) => api.send(method, path, body: body, token: token));

  Future<Json> upload(String path, String field, UploadFile file,
          [Map<String, String> fields = const {}]) =>
      _asUser((token) =>
          api.upload(path, field, file, fields: fields, token: token));

  /// A file only some people may see, such as an applicant's document.
  Future<Uint8List> download(String path) =>
      _asUser((token) => api.download(path, token: token));

  /// How many things a list in the API has.
  Future<int> count(String path) async {
    final reply = await call(
        'GET', '$path${path.contains('?') ? '&' : '?'}per_page=1');
    return (reply['meta'] as Map?)?['total'] as int? ??
        (reply['data'] as List).length;
  }

  /// The `data` of a GET that returns one thing.
  Future<Json> one(String path) async =>
      (await call('GET', path))['data'] as Json;

  /// The `data` of a GET that returns a list, reading every page of it.
  Future<List<Json>> list(String path) async {
    final all = <Json>[];
    for (var page = 1;; page++) {
      final reply = await call('GET',
          page == 1 ? path : '$path${path.contains('?') ? '&' : '?'}page=$page');
      all.addAll((reply['data'] as List).cast<Json>());
      final last = (reply['meta'] as Map?)?['last_page'] as int? ?? 1;
      if (page >= last) return all;
    }
  }

  Future<T> _asUser<T>(Future<T> Function(String token) request) async {
    final token = _token;
    if (token == null) throw const ApiException(401, 'Sign in again');
    try {
      return await request(token);
    } on ApiException catch (e) {
      if (e.endsSession && _token == token) await _forget(_ended(e));
      rethrow;
    }
  }

  static String _ended(ApiException e) =>
      e.status == 401 ? 'Your session has ended. Sign in again.' : e.message;

  /// For images only members may see.
  Map<String, String> get imageHeaders => {'Authorization': 'Bearer $_token'};

  /// Takes a changed account from the API, such as after an edit.
  Future<void> updateUser(Json changed) async {
    _applyUser(changed);
    notifyListeners();
    await _save();
  }

  /// Throws what [Api.send] throws.
  Future<void> signIn(String identifier, String password) async {
    final reply = await api.send('POST', 'auth/login', body: {
      ..._who(identifier),
      'password': password,
      'device_name': _device,
    });
    await start(reply['data'] as Json);
  }

  static const _device = 'DumaBuy for Windows';

  /// Makes an account from an email or phone number. It isn't signed in until
  /// [start] is given what this returns. Throws what [Api.send] throws.
  Future<Json> register(String name, String contact, String password) async {
    final reply = await api.send('POST', 'auth/register', body: {
      'name': name.trim(),
      if (contact.contains('@'))
        'email': contact.trim()
      else ...{
        'phone': contact.trim(),
        'phone_country': 'MW',
      },
      'password': password,
      'password_confirmation': password,
      'device_name': _device,
    });
    return reply['data'] as Json;
  }

  /// Opens the app with the user and token a sign-in or [register] gave.
  Future<void> start(Json data) async {
    _token = (data['token'] as Json)['access_token'] as String;
    _applyUser(data['user'] as Json);
    restaurants = branches = null;
    institutions = null;
    notice = null;
    notifyListeners();
    await _save();
    unawaited(refresh());
  }

  /// Sends a reset code to the account's verified email or phone, if there is
  /// one. The API answers the same either way. Throws what [Api.send] throws.
  Future<void> forgotPassword(String identifier) =>
      api.send('POST', 'auth/password/forgot', body: _who(identifier));

  /// Sets a new password, which signs the account out everywhere. Throws what
  /// [Api.send] throws.
  Future<void> resetPassword(String identifier, String code, String password) =>
      api.send('POST', 'auth/password/reset', body: {
        ..._who(identifier),
        'code': code,
        'password': password,
        'password_confirmation': password,
      });

  Future<void> signOut() async {
    final token = _token;
    if (token == null) return;
    // Signing out must work offline too, so this doesn't wait for the API.
    unawaited(api.send('POST', 'auth/logout', token: token).then((_) {},
        onError: (Object e) => debugPrint('API sign-out failed: $e')));
    await _forget();
  }

  static Map<String, String> _who(String identifier) =>
      {'identifier': identifier.trim(), 'phone_country': 'MW'};

  void _applyUser(Json user) {
    this.user = user;
    name = user['name'] as String;
    contact = user['email'] as String? ?? user['phone'] as String? ?? '';
  }

  Future<void> _forget([String? why]) async {
    _token = null;
    notice = why;
    name = contact = '';
    user = const {};
    _restaurantId = _institutionId = null;
    _workspace = null;
    _branchIds = {};
    restaurants = branches = null;
    institutions = null;
    restaurantsError = branchesError = null;
    notifyListeners();
    try {
      await store.clear();
    } catch (e) {
      debugPrint('Session clear failed: $e');
    }
  }

  Future<void> _save() async {
    final token = _token;
    if (token == null) return;
    try {
      await store.write({
        'token': token,
        'name': name,
        'contact': contact,
        if (smallSidebar) 'sidebar': 'small',
        if (_restaurantId != null) 'restaurant': '$_restaurantId',
        if (_institutionId != null) 'institution': '$_institutionId',
        if (_workspace case final w?) 'workspace': w.name,
        if (_branchIds.isNotEmpty)
          'branches': jsonEncode({
            for (final MapEntry(:key, :value) in _branchIds.entries)
              '$key': value,
          }),
      });
    } catch (e) {
      // Still signed in, only not after a restart.
      debugPrint('Session write failed: $e');
    }
  }
}

/// Gives the [Session] to the widgets below, which rebuild when it changes.
class SessionScope extends InheritedNotifier<Session> {
  const SessionScope(
      {super.key, required Session session, required super.child})
      : super(notifier: session);

  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  /// For callbacks, which have nothing to rebuild.
  static Session read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}
