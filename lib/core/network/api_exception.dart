import 'dart:io';

import 'package:dio/dio.dart';

/// Broad category of an API failure. Screens branch on this (and on
/// [ApiException.code] where they need the exact reason), never on the
/// message text.
enum ApiErrorKind {
  badRequest,
  unauthenticated,
  forbidden,
  notFound,
  conflict,
  validation,
  rateLimited,
  server,
  network,
  timeout,
  cancelled,
  unknown,
}

/// A failed API call, built from the Duma error envelope
/// `{ "message": string, "code": string, "errors"?: {field: [messages]} }`
/// (swivt-api `bootstrap/app.php`), or from a transport failure.
class ApiException implements Exception {
  const ApiException({
    required this.kind,
    required this.code,
    required this.message,
    this.statusCode,
    this.fieldErrors = const {},
    this.retryAfter,
  });

  final ApiErrorKind kind;

  /// The envelope's machine-readable `code`, e.g. `invalid_credentials`,
  /// `stale_resource`, `account_suspended`. For transport failures one of
  /// `network_error`, `timeout`, `cancelled`, `unexpected_response`.
  final String code;

  /// Text that is safe to show to the user.
  final String message;

  final int? statusCode;

  /// `errors` of a 422 `validation_failed` response, by field name.
  final Map<String, List<String>> fieldErrors;

  /// From the `Retry-After` header of a 429 response.
  final Duration? retryAfter;

  static const accountSuspended = 'account_suspended';
  static const accountClosed = 'account_closed';
  static const staleResource = 'stale_resource';
  static const invalidCredentials = 'invalid_credentials';
  static const validationFailed = 'validation_failed';

  bool get isStaleResource => code == staleResource;

  /// True when the stored session can no longer be used: the token was
  /// rejected, or the account was suspended or closed.
  bool get endsSession =>
      kind == ApiErrorKind.unauthenticated ||
      code == accountSuspended ||
      code == accountClosed;

  /// The first message for [field] in [fieldErrors], if any.
  String? fieldError(String field) {
    final messages = fieldErrors[field];
    return (messages == null || messages.isEmpty) ? null : messages.first;
  }

  /// Builds an exception from an HTTP error response.
  factory ApiException.fromResponse({
    required int statusCode,
    Object? data,
    Map<String, List<String>> headers = const {},
  }) {
    final kind = _kindForStatus(statusCode);
    final envelope = data is Map ? data : const {};
    final code = envelope['code'];
    final message = envelope['message'];

    return ApiException(
      kind: kind,
      statusCode: statusCode,
      code: code is String && code.isNotEmpty ? code : _defaultCode(kind),
      // A 500's message is never shown: production returns a generic one,
      // and anything else (a proxy page, a debug trace) is not for users.
      message: kind != ApiErrorKind.server &&
              message is String &&
              message.trim().isNotEmpty
          ? message
          : _defaultMessage(kind, statusCode),
      fieldErrors: _parseFieldErrors(envelope['errors']),
      retryAfter: statusCode == 429 ? parseRetryAfter(headers) : null,
    );
  }

  /// Converts any Dio failure into an [ApiException].
  factory ApiException.fromDioException(DioException e) {
    final error = e.error;
    if (error is ApiException) return error;

    switch (e.type) {
      case DioExceptionType.badResponse:
        final response = e.response;
        if (response?.statusCode != null) {
          return ApiException.fromResponse(
            statusCode: response!.statusCode!,
            data: response.data,
            headers: response.headers.map,
          );
        }
        return _unexpected();
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException(
          kind: ApiErrorKind.timeout,
          code: 'timeout',
          message: 'The Duma server took too long to respond. Please try again.',
        );
      case DioExceptionType.cancel:
        return const ApiException(
          kind: ApiErrorKind.cancelled,
          code: 'cancelled',
          message: 'The request was cancelled.',
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return network;
      case DioExceptionType.unknown:
        if (error is SocketException ||
            error is HandshakeException ||
            error is HttpException) {
          return network;
        }
        return _unexpected();
    }
  }

  static const network = ApiException(
    kind: ApiErrorKind.network,
    code: 'network_error',
    message: "Can't reach the Duma server. Check your connection and try again.",
  );

  static ApiException _unexpected() => const ApiException(
        kind: ApiErrorKind.unknown,
        code: 'unexpected_response',
        message: 'Something went wrong. Please try again.',
      );

  /// A response that succeeded but did not have the documented shape.
  static ApiException unexpectedResponse() => _unexpected();

  static ApiErrorKind _kindForStatus(int status) => switch (status) {
        400 => ApiErrorKind.badRequest,
        401 => ApiErrorKind.unauthenticated,
        403 => ApiErrorKind.forbidden,
        404 => ApiErrorKind.notFound,
        409 => ApiErrorKind.conflict,
        422 => ApiErrorKind.validation,
        429 => ApiErrorKind.rateLimited,
        >= 500 => ApiErrorKind.server,
        _ => ApiErrorKind.unknown,
      };

  static String _defaultCode(ApiErrorKind kind) => switch (kind) {
        ApiErrorKind.badRequest => 'bad_request',
        ApiErrorKind.unauthenticated => 'unauthenticated',
        ApiErrorKind.forbidden => 'forbidden',
        ApiErrorKind.notFound => 'not_found',
        ApiErrorKind.conflict => 'conflict',
        ApiErrorKind.validation => validationFailed,
        ApiErrorKind.rateLimited => 'too_many_requests',
        ApiErrorKind.server => 'server_error',
        _ => 'http_error',
      };

  static String _defaultMessage(ApiErrorKind kind, int status) =>
      switch (kind) {
        ApiErrorKind.badRequest => 'The request could not be understood.',
        ApiErrorKind.unauthenticated => 'Your session has ended. Please sign in again.',
        ApiErrorKind.forbidden => "You don't have permission to do this.",
        ApiErrorKind.notFound => 'The requested item was not found.',
        ApiErrorKind.conflict =>
          'This was changed by someone else. Reload it and try again.',
        ApiErrorKind.validation => 'Please check the highlighted fields.',
        ApiErrorKind.rateLimited => 'Too many requests. Please try again later.',
        ApiErrorKind.server => 'Something went wrong on the Duma server. Please try again later.',
        _ => 'Request failed ($status).',
      };

  static Map<String, List<String>> _parseFieldErrors(Object? errors) {
    if (errors is! Map) return const {};
    final result = <String, List<String>>{};
    errors.forEach((key, value) {
      if (key is! String) return;
      if (value is List) {
        result[key] = value.whereType<String>().toList(growable: false);
      } else if (value is String) {
        result[key] = [value];
      }
    });
    return Map.unmodifiable(result);
  }

  /// Parses `Retry-After` as delay seconds or an HTTP date. Null when absent
  /// or unparseable.
  static Duration? parseRetryAfter(
    Map<String, List<String>> headers, {
    DateTime? now,
  }) {
    String? value;
    headers.forEach((key, values) {
      if (key.toLowerCase() == 'retry-after' && values.isNotEmpty) {
        value = values.first.trim();
      }
    });
    if (value == null || value!.isEmpty) return null;

    final seconds = int.tryParse(value!);
    if (seconds != null) {
      return seconds < 0 ? Duration.zero : Duration(seconds: seconds);
    }
    try {
      final at = HttpDate.parse(value!);
      final delay = at.difference((now ?? DateTime.now()).toUtc());
      return delay.isNegative ? Duration.zero : delay;
    } on FormatException {
      return null;
    } on HttpException {
      return null;
    }
  }

  @override
  String toString() =>
      'ApiException($kind, ${statusCode ?? '-'}, $code: $message)';
}
