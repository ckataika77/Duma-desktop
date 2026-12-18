import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'api_exception.dart';

/// Returns the current bearer token, or null when signed out.
typedef TokenReader = Future<String?> Function();

/// Called when the server says a session is no longer valid (401, or 403
/// `account_suspended` / `account_closed`) for a request that carried a
/// token. [code] is the envelope code; [rejectedToken] is the exact token
/// that request carried, so a late response for an older session can be told
/// apart from one for the current session.
typedef SessionInvalidCallback = void Function(
    String code, String rejectedToken);

typedef Delay = Future<void> Function(Duration duration);

/// `RequestOptions.extra` key: set to false for guest endpoints such as
/// `auth/login`, which must never carry a bearer token (the API answers a
/// still-valid token with 403 `already_authenticated`).
const kAuthenticated = 'duma.authenticated';

/// `RequestOptions.extra` key: use this token instead of the stored one
/// (e.g. to revoke a token that could not be saved). Still only sent to the
/// API origin.
const kBearerOverride = 'duma.bearerOverride';

/// `RequestOptions.extra` key holding the token a request was sent with, or
/// null when it was sent without one.
const kSentToken = 'duma.sentToken';
const _kRetryCount = 'duma.retryCount';

/// The single HTTP client for the Duma API.
///
/// Every failure surfaces as an [ApiException]; callers never see a
/// [DioException].
class ApiClient {
  ApiClient({
    required AppConfig config,
    required TokenReader readToken,
    SessionInvalidCallback? onSessionInvalid,
    HttpClientAdapter? adapter,
    Delay? delay,
    Duration maxRetryAfter = const Duration(seconds: 10),
  }) : dio = Dio(
          BaseOptions(
            baseUrl: config.dioBaseUrl,
            connectTimeout: config.connectTimeout,
            receiveTimeout: config.receiveTimeout,
            sendTimeout: config.sendTimeout,
            responseType: ResponseType.json,
            headers: const {'Accept': 'application/json'},
          ),
        ) {
    if (adapter != null) dio.httpClientAdapter = adapter;
    dio.interceptors.addAll([
      AuthInterceptor(
        apiOrigin: Uri.parse(config.apiBaseUrl),
        readToken: readToken,
        onSessionInvalid: onSessionInvalid,
      ),
      RetryAfterInterceptor(
        dio: dio,
        delay: delay ?? Future<void>.delayed,
        maxWait: maxRetryAfter,
      ),
    ]);
  }

  final Dio dio;

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
    CancelToken? cancelToken,
  }) =>
      _json(() => dio.get<Object?>(
            path,
            queryParameters: query,
            cancelToken: cancelToken,
            options: Options(extra: {kAuthenticated: authenticated}),
          ));

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? data,
    bool authenticated = true,
    CancelToken? cancelToken,
  }) =>
      _json(() => dio.post<Object?>(
            path,
            data: data,
            cancelToken: cancelToken,
            options: Options(
              extra: {kAuthenticated: authenticated},
              contentType: Headers.jsonContentType,
            ),
          ));

  /// A POST whose response body is not needed (e.g. 204 No Content).
  /// [bearerToken] replaces the stored token for this request only.
  Future<void> postNoContent(
    String path, {
    Object? data,
    bool authenticated = true,
    String? bearerToken,
    CancelToken? cancelToken,
  }) =>
      _guard(() => dio.post<Object?>(
            path,
            data: data,
            cancelToken: cancelToken,
            options: Options(
              extra: {
                kAuthenticated: authenticated,
                kBearerOverride: ?bearerToken,
              },
              contentType: Headers.jsonContentType,
            ),
          ));

  /// PATCH or PUT with a JSON body, returning the JSON response. Never
  /// retried (only GET and HEAD are, see [RetryAfterInterceptor]).
  Future<Map<String, dynamic>> sendJson(
    String method,
    String path, {
    required Object data,
    CancelToken? cancelToken,
  }) =>
      _json(() => dio.request<Object?>(
            path,
            data: data,
            cancelToken: cancelToken,
            options: Options(
              method: method,
              contentType: Headers.jsonContentType,
            ),
          ));

  /// DELETE, optionally with a JSON body; expects 204 or a JSON body that
  /// is ignored.
  Future<void> delete(String path, {Object? data, CancelToken? cancelToken}) =>
      _guard(() => dio.delete<Object?>(
            path,
            data: data,
            cancelToken: cancelToken,
            options: Options(contentType: Headers.jsonContentType),
          ));

  /// DELETE with a JSON body, returning the JSON response.
  Future<Map<String, dynamic>> deleteJson(String path,
          {required Object data, CancelToken? cancelToken}) =>
      _json(() => dio.delete<Object?>(
            path,
            data: data,
            cancelToken: cancelToken,
            options: Options(contentType: Headers.jsonContentType),
          ));

  /// Multipart POST (e.g. an image upload) with upload progress.
  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required FormData data,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) =>
      _json(() => dio.post<Object?>(
            path,
            data: data,
            cancelToken: cancelToken,
            onSendProgress: onSendProgress,
          ));

  /// GET of a binary body, e.g. a protected image that needs the bearer
  /// token (so it cannot be loaded with `Image.network`).
  Future<List<int>> getBytes(String path, {CancelToken? cancelToken}) async {
    final response = await _guard(() => dio.get<Object?>(
          path,
          cancelToken: cancelToken,
          options: Options(responseType: ResponseType.bytes),
        ));
    final data = response.data;
    if (data is List<int>) return data;
    throw ApiException.unexpectedResponse();
  }

  Future<Map<String, dynamic>> _json(
      Future<Response<Object?>> Function() send) async {
    final response = await _guard(send);
    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    throw ApiException.unexpectedResponse();
  }

  Future<Response<Object?>> _guard(
      Future<Response<Object?>> Function() send) async {
    try {
      return await send();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

/// Adds `Authorization: Bearer …` to authenticated requests for the Duma API
/// origin only, strips it from everything else, and reports rejected
/// sessions together with the token that was rejected.
///
/// The token is sent only when the request's scheme, host and effective port
/// equal those of the configured API base URL. Absolute URLs elsewhere (CDN
/// or object-storage images, external links) never receive it. Redirects
/// cannot leak it either: `dart:io` drops `Authorization` when a redirect
/// leaves the original origin.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.apiOrigin,
    required this.readToken,
    this.onSessionInvalid,
  });

  /// Any URL on the API; only its scheme, host and port are used.
  final Uri apiOrigin;
  final TokenReader readToken;
  final SessionInvalidCallback? onSessionInvalid;

  /// Whether [target] has the same scheme, host and effective port as the
  /// API (`Uri.port` gives 443/80 when the port is implicit).
  static bool isSameOrigin(Uri target, Uri origin) =>
      target.scheme.toLowerCase() == origin.scheme.toLowerCase() &&
      target.host.toLowerCase() == origin.host.toLowerCase() &&
      target.port == origin.port;

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    options.headers.remove('Authorization');
    options.extra[kSentToken] = null;

    if (options.extra[kAuthenticated] != false &&
        isSameOrigin(options.uri, apiOrigin)) {
      final override = options.extra[kBearerOverride];
      final token = override is String ? override : await readToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
        options.extra[kSentToken] = token;
      }
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final response = err.response;
    final sentToken = err.requestOptions.extra[kSentToken];
    if (response != null && sentToken is String) {
      final status = response.statusCode;
      final data = response.data;
      final code = data is Map ? data['code'] : null;
      if (status == 401) {
        onSessionInvalid?.call(
            code is String ? code : 'unauthenticated', sentToken);
      } else if (status == 403 &&
          (code == ApiException.accountSuspended ||
              code == ApiException.accountClosed)) {
        onSessionInvalid?.call(code as String, sentToken);
      }
    }
    handler.next(err);
  }
}

/// Honours `Retry-After` on HTTP 429 for idempotent requests only (GET and
/// HEAD), once, and only when the wait is short. Anything else — including
/// every POST, PUT, PATCH and DELETE — fails with an [ApiException] carrying
/// [ApiException.retryAfter] so the screen can tell the user when to retry.
class RetryAfterInterceptor extends Interceptor {
  RetryAfterInterceptor({
    required this.dio,
    required this.delay,
    required this.maxWait,
  });

  final Dio dio;
  final Delay delay;
  final Duration maxWait;

  static const _idempotent = {'GET', 'HEAD'};

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final response = err.response;
    final retries = (options.extra[_kRetryCount] as int?) ?? 0;

    if (response?.statusCode != 429 ||
        !_idempotent.contains(options.method.toUpperCase()) ||
        retries >= 1) {
      return handler.next(err);
    }
    final wait = ApiException.parseRetryAfter(response!.headers.map);
    if (wait == null || wait > maxWait) return handler.next(err);

    await delay(wait);
    if (options.cancelToken?.isCancelled ?? false) return handler.next(err);

    options.extra[_kRetryCount] = retries + 1;
    try {
      handler.resolve(await dio.fetch<Object?>(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }
}
