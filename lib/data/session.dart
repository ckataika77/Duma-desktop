import 'dart:async';

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'session_store.dart';

/// What a member may do, as in the API's RestaurantRole.
enum Can { editProfile, manageBranches, manageStaff, manageMenu, pause, stock }

/// A restaurant the signed-in user belongs to.
class MyRestaurant {
  MyRestaurant.fromApi(Json j)
      : id = j['id'] as int,
        name = j['name'] as String,
        status = j['status'] as String,
        role = (j['my_membership'] as Map?)?['role'] as String? ?? '',
        allBranches =
            ((j['my_membership'] as Map?)?['branch_ids'] as List? ?? const [])
                .isEmpty;

  final int id;
  final String name;
  final String status;
  final String role;

  /// Whether the user covers every branch, rather than some of them.
  final bool allBranches;

  bool can(Can ability) => switch (role) {
        'owner' => true,
        'manager' => ability != Can.editProfile,
        'cashier' => ability == Can.pause || ability == Can.stock,
        'kitchen' => ability == Can.stock,
        _ => false,
      };

  /// The shared menu belongs to every branch, so it needs all of them.
  bool get canEditMenu =>
      role == 'owner' || (can(Can.manageMenu) && allBranches);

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

/// Who is signed in, and their restaurants.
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

  /// The restaurant being worked on: the one chosen last, or the first.
  MyRestaurant? get restaurant {
    final all = restaurants ?? const [];
    return all.where((r) => r.id == _restaurantId).firstOrNull ??
        all.firstOrNull;
  }

  Future<void> choose(int restaurantId) async {
    _restaurantId = restaurantId;
    notifyListeners();
    await _save();
  }

  /// Why [restaurants] could not be read, if the last try failed.
  String? restaurantsError;

  /// Restores the last session. It opens at once on the saved details, and the
  /// API is asked in the background whether it still stands.
  Future<void> restore() async {
    try {
      final saved = await store.read();
      _token = saved['token'];
      name = saved['name'] ?? '';
      contact = saved['contact'] ?? '';
      _restaurantId = int.tryParse(saved['restaurant'] ?? '');
    } catch (e) {
      debugPrint('Session read failed: $e');
    }
    ready = true;
    notifyListeners();
    await refresh();
  }

  /// Re-reads the user and their restaurants. Signs out if the API has ended
  /// the session; offline, what is on screen stays.
  Future<void> refresh() async {
    final token = _token;
    if (token == null) return;
    restaurantsError = null;
    notifyListeners();
    try {
      final [me, mine] = await Future.wait([
        api.send('GET', 'me', token: token),
        api.send('GET', 'restaurants', token: token),
      ]);
      // Signed out, or in as someone else, meanwhile.
      if (_token != token) return;
      _applyUser(me['data'] as Json);
      restaurants = [
        for (final r in mine['data'] as List)
          MyRestaurant.fromApi(r as Json),
      ];
      notifyListeners();
      await _save();
    } catch (e) {
      if (_token != token) return;
      if (e is ApiException && e.status == 401) return _forget();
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

  Future<Json> _asUser(Future<Json> Function(String token) request) async {
    final token = _token;
    if (token == null) throw const ApiException(401, 'Sign in again');
    try {
      return await request(token);
    } on ApiException catch (e) {
      if (e.status == 401 && _token == token) await _forget();
      rethrow;
    }
  }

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
      'device_name': 'DumaBuy Restaurant Hub (Windows)',
    });
    final data = reply['data'] as Json;
    _token = (data['token'] as Json)['access_token'] as String;
    _applyUser(data['user'] as Json);
    restaurants = null;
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

  Future<void> _forget() async {
    _token = null;
    name = contact = '';
    user = const {};
    _restaurantId = null;
    restaurants = null;
    restaurantsError = null;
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
        if (_restaurantId != null) 'restaurant': '$_restaurantId',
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
