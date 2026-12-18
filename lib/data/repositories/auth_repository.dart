import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/auth_token.dart';
import '../models/user.dart';

class LoginResult {
  const LoginResult({required this.user, required this.token});
  final User user;
  final AuthToken token;
}

/// Sign-in, profile and sign-out against the Duma token API
/// (swivt-api `routes/api.php`, `auth/*` and `me`).
class AuthRepository {
  AuthRepository(this._api);

  final ApiClient _api;

  /// `POST /auth/login`. A guest endpoint: no bearer token is sent.
  ///
  /// Response: `{ data: { user: UserResource, token: { access_token,
  /// token_type, expires_at } } }`.
  Future<LoginResult> login({
    required String identifier,
    required String password,
    required String deviceName,
    CancelToken? cancelToken,
  }) async {
    final json = await _api.postJson(
      'auth/login',
      data: {
        'identifier': identifier.trim(),
        'password': password,
        'device_name': deviceName,
      },
      authenticated: false,
      cancelToken: cancelToken,
    );
    try {
      final data = json['data'] as Map<String, dynamic>;
      return LoginResult(
        user: User.fromJson(data['user'] as Map<String, dynamic>),
        token: AuthToken.fromJson(data['token'] as Map<String, dynamic>),
      );
    } on Object {
      throw ApiException.unexpectedResponse();
    }
  }

  /// `GET /me`: the signed-in user. Used to validate a restored session.
  Future<User> me({CancelToken? cancelToken}) async {
    final json = await _api.getJson('me', cancelToken: cancelToken);
    try {
      return User.fromJson(json['data'] as Map<String, dynamic>);
    } on Object {
      throw ApiException.unexpectedResponse();
    }
  }

  /// `POST /auth/logout`: revokes only the token used for the request
  /// (204 No Content). [bearerToken] revokes that token instead of the
  /// stored one, e.g. a just-issued token that could not be saved.
  Future<void> logout({String? bearerToken, CancelToken? cancelToken}) =>
      _api.postNoContent('auth/logout',
          bearerToken: bearerToken, cancelToken: cancelToken);
}
