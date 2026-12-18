import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/token_store.dart';
import '../core/network/api_exception.dart';
import '../data/models/auth_token.dart';
import '../data/models/user.dart';
import 'core_providers.dart';

/// Whether someone is signed in on this device.
sealed class Session {
  const Session();
}

class SignedOut extends Session {
  const SignedOut({this.notice});

  /// Why the user was signed out, or what went wrong while signing out,
  /// when it was not simply their own choice. Shown on the sign-in screen.
  final String? notice;
}

class SignedIn extends Session {
  const SignedIn({required this.user, required this.token});
  final User user;
  final AuthToken token;
}

/// The server accepted the sign-in, but this computer could not save it.
/// The new token was revoked again where possible, so nothing is left
/// signed in.
class SignInNotSavedException implements Exception {
  const SignInNotSavedException(this.cause);

  /// The storage error (never contains the token).
  final Object cause;

  static const message =
      "You signed in, but this computer couldn't save your sign-in securely, "
      'so you have not been signed in. Please try again. If it keeps happening, '
      'contact your administrator.';

  @override
  String toString() => 'SignInNotSavedException(${cause.runtimeType})';
}

/// The current session.
///
/// Building it restores the session saved on this device: no token means
/// signed out; an expired token is discarded without a request; otherwise
/// `GET /me` validates it. A rejected token or a suspended or closed account
/// clears it. Any other failure (no network, server error) keeps the token
/// and surfaces as an error, so the user can retry instead of losing the
/// session to a dropped connection.
final sessionProvider =
    AsyncNotifierProvider<SessionController, Session>(SessionController.new);

/// The signed-in user, or null.
final currentUserProvider = Provider<User?>((ref) {
  final session = ref.watch(sessionProvider).value;
  return session is SignedIn ? session.user : null;
});

class SessionController extends AsyncNotifier<Session> {
  CancelToken? _restore;

  /// The local sign-out in progress, shared by every caller that asks for
  /// one meanwhile, so concurrent sign-outs run once and end in one state.
  Future<void>? _forgetting;

  @override
  Future<Session> build() async {
    final cancel = _restore = CancelToken();
    ref.onDispose(() => cancel.cancel('Session provider disposed'));

    final store = ref.read(tokenStoreProvider);
    final AuthToken? token;
    try {
      token = await store.read();
    } on SessionRestoreBlockedException catch (e) {
      // Not used, not even for GET /me: it may be a signed-out token. Revoke
      // it so that it cannot be used anywhere; the user signs in again.
      _revokeQuietly(e.token);
      return const SignedOut(notice: restoreBlockedNotice);
    }
    if (token == null) return const SignedOut();

    if (token.isExpiredAt(ref.read(clockProvider)())) {
      return SignedOut(
        notice: await _clearForRestore(
            store, 'Your session has expired. Please sign in again.'),
      );
    }

    try {
      final user =
          await ref.read(authRepositoryProvider).me(cancelToken: cancel);
      return SignedIn(user: user, token: token);
    } on ApiException catch (e) {
      if (e.endsSession) {
        return SignedOut(notice: await _clearForRestore(store, noticeFor(e.code)));
      }
      rethrow;
    }
  }

  static const restoreBlockedNotice =
      "Duma Desktop couldn't confirm that the saved sign-in on this computer "
      'is still safe to use, so it has not been used. Please sign in again.';

  /// Best-effort server revoke of a token that will not be used. A 401 here
  /// cannot end any session: none is signed in with this token.
  void _revokeQuietly(AuthToken token) {
    unawaited(ref
        .read(authRepositoryProvider)
        .logout(bearerToken: token.accessToken)
        .then<void>((_) {}, onError: (Object _) {}));
  }

  /// Clears an unusable saved token during restore. A storage failure does
  /// not turn into a restore error: the user is signed out either way.
  Future<String> _clearForRestore(TokenStore store, String notice) async {
    try {
      await store.clear();
      return notice;
    } on Object catch (e) {
      return _withStorageWarning(notice, e);
    }
  }

  /// Signs in and saves the token.
  ///
  /// Throws [ApiException] when the server refuses, and
  /// [SignInNotSavedException] when the token cannot be saved on this
  /// computer (the new token is then revoked again where possible). The
  /// session is unchanged on failure, so the sign-in screen shows the error.
  Future<void> login({
    required String identifier,
    required String password,
    CancelToken? cancelToken,
  }) async {
    final repository = ref.read(authRepositoryProvider);
    final result = await repository.login(
      identifier: identifier,
      password: password,
      deviceName: ref.read(deviceNameProvider),
      cancelToken: cancelToken,
    );

    // A sign-out still deleting the previous token must finish first, or it
    // could delete the new one.
    await _forgetting;

    final store = ref.read(tokenStoreProvider);
    try {
      await store.write(result.token);
    } on Object catch (storageError) {
      // Best-effort clean-up; its own failures must not hide the real error.
      try {
        await repository.logout(bearerToken: result.token.accessToken);
      } on Object {
        // The token then expires on its own (30 days).
      }
      try {
        await store.clear();
      } on Object {
        // Nothing usable was saved, or it is blocked from restoring.
      }
      throw SignInNotSavedException(storageError);
    }

    if (!ref.mounted) return;
    state = AsyncData(SignedIn(user: result.user, token: result.token));
  }

  /// Revokes the token on the server, then signs out here. The local session
  /// always ends, even if the server cannot be reached or the saved token
  /// cannot be deleted; the notice then says what is left over. Never throws.
  ///
  /// Only the session that was current when this was called is ended. The
  /// revoke request can take a while; if that session ended some other way
  /// meanwhile (e.g. a 401 elsewhere) and someone signed in again, the newer
  /// session is left untouched.
  Future<void> logout() async {
    final ending = state.value;
    if (ending is! SignedIn) {
      // Already signed out: join a sign-out still in progress, if any.
      if (ending is SignedOut) return _forgetting ?? Future.value();
      return _forget(null);
    }
    final token = ending.token.accessToken;

    String? notice;
    try {
      // Revoke exactly this session's token, whatever is stored by the time
      // the request is sent.
      await ref.read(authRepositoryProvider).logout(bearerToken: token);
    } on ApiException catch (e) {
      if (!e.endsSession) {
        notice = 'Signed out on this computer, but the Duma server could '
            'not be reached to revoke the session.';
      }
    } on Object {
      notice = 'Signed out on this computer, but the session could not be '
          'revoked on the Duma server.';
    }

    final current = state.value;
    if (current is SignedIn && current.token.accessToken == token) {
      // Still the same session: end it here.
      return _forget(notice);
    }
    // This session already ended while the request was in flight (a forced
    // sign-out cleared its token and set its notice). Join that sign-out if
    // it is still running; never touch a session that started since.
    if (current is SignedOut) return _forgetting ?? Future.value();
  }

  /// Signs out here without contacting the server (from the restore error
  /// screen, when the server is unreachable). Never throws.
  Future<void> forgetLocally() => _forget(null);

  /// Called by the HTTP client when a request carrying [rejectedToken] was
  /// refused with 401, or 403 `account_suspended` / `account_closed`.
  ///
  /// Only ends the session when [rejectedToken] is the current session's
  /// token: a late response for an older session (signed out, then signed in
  /// again) is ignored.
  void sessionInvalidated(String code, String rejectedToken) {
    // During restore build() handles the response itself.
    final session = state.value;
    if (session is! SignedIn) return;
    if (session.token.accessToken != rejectedToken) return;
    unawaited(_forget(noticeFor(code)));
  }

  /// Signs out locally. Concurrent calls share one run; the first caller's
  /// notice wins. Never throws.
  Future<void> _forget(String? notice) =>
      _forgetting ??= _runForget(notice).whenComplete(() => _forgetting = null);

  Future<void> _runForget(String? notice) async {
    _restore?.cancel('Signed out');
    // Leave the hub at once, before touching storage, so a slow or failing
    // delete can never keep an unusable session on screen.
    _setSignedOut(notice);
    try {
      await ref.read(tokenStoreProvider).clear();
    } on Object catch (e) {
      _setSignedOut(_withStorageWarning(notice, e));
    }
  }

  void _setSignedOut(String? notice) {
    if (ref.mounted) state = AsyncData(SignedOut(notice: notice));
  }

  static String _withStorageWarning(String? notice, Object error) {
    final prevented =
        error is TokenStorageException && error.restorePrevented;
    final warning = prevented
        ? "This computer couldn't delete the saved sign-in, but it has been "
            'blocked and will not be used again.'
        : "This computer couldn't delete the saved sign-in. If Duma Desktop "
            'signs you in again by itself, sign out again and contact your '
            'administrator.';
    return notice == null ? 'Signed out. $warning' : '$notice $warning';
  }

  static String noticeFor(String code) => switch (code) {
        ApiException.accountSuspended =>
          'This account has been suspended. Contact your restaurant owner or Duma support.',
        ApiException.accountClosed => 'This account is closed.',
        _ => 'Your session has ended. Please sign in again.',
      };
}
