import 'dart:io';

import 'package:dio/dio.dart';
import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('error envelope parsing', () {
    for (final (status, code, kind) in [
      (400, 'bad_request', ApiErrorKind.badRequest),
      (401, 'unauthenticated', ApiErrorKind.unauthenticated),
      (403, 'forbidden', ApiErrorKind.forbidden),
      (404, 'not_found', ApiErrorKind.notFound),
      (409, 'stale_resource', ApiErrorKind.conflict),
      (422, 'validation_failed', ApiErrorKind.validation),
      (429, 'too_many_requests', ApiErrorKind.rateLimited),
      (500, 'server_error', ApiErrorKind.server),
    ]) {
      test('$status $code', () {
        final e = ApiException.fromResponse(
          statusCode: status,
          data: {'message': 'Server says $code', 'code': code},
        );
        expect(e.kind, kind);
        expect(e.code, code);
        expect(e.statusCode, status);
      });
    }

    test('keeps the server message, except for 500s', () {
      expect(
          ApiException.fromResponse(statusCode: 409, data: {
            'message': 'This was changed by someone else.',
            'code': 'stale_resource',
          }).message,
          'This was changed by someone else.');
      final server = ApiException.fromResponse(statusCode: 500, data: {
        'message': 'SQLSTATE[42P01] relation does not exist',
        'code': 'server_error',
      });
      expect(server.message, isNot(contains('SQLSTATE')));
    });

    test('parses validation errors by field', () {
      final e = ApiException.fromResponse(statusCode: 422, data: {
        'message': 'Enter a valid email address or mobile number.',
        'code': 'validation_failed',
        'errors': {
          'identifier': ['Enter a valid email address or mobile number.'],
          'device_name': ['The device name field is required.', 'Second.'],
        },
      });
      expect(e.fieldError('identifier'),
          'Enter a valid email address or mobile number.');
      expect(e.fieldErrors['device_name'], hasLength(2));
      expect(e.fieldError('password'), isNull);
    });

    test('distinguishes invalid credentials from field validation', () {
      final e = ApiException.fromResponse(statusCode: 422, data: {
        'message': 'These credentials do not match our records.',
        'code': 'invalid_credentials',
      });
      expect(e.kind, ApiErrorKind.validation);
      expect(e.code, ApiException.invalidCredentials);
      expect(e.fieldErrors, isEmpty);
    });

    test('flags responses that end the session', () {
      ApiException of(int status, String code) => ApiException.fromResponse(
          statusCode: status, data: {'message': 'x', 'code': code});
      expect(of(401, 'unauthenticated').endsSession, isTrue);
      expect(of(403, 'account_suspended').endsSession, isTrue);
      expect(of(403, 'account_closed').endsSession, isTrue);
      expect(of(403, 'forbidden').endsSession, isFalse);
      expect(of(409, 'stale_resource').isStaleResource, isTrue);
    });

    test('falls back when the body is not the envelope', () {
      final e = ApiException.fromResponse(
          statusCode: 502, data: '<html>Bad gateway</html>');
      expect(e.kind, ApiErrorKind.server);
      expect(e.code, 'server_error');
      expect(e.message, isNot(contains('<html>')));

      final empty = ApiException.fromResponse(statusCode: 404, data: null);
      expect(empty.code, 'not_found');
      expect(empty.message, isNotEmpty);
    });

    test('reads Retry-After seconds on 429', () {
      final e = ApiException.fromResponse(
        statusCode: 429,
        data: {'message': 'Too many requests.', 'code': 'too_many_requests'},
        headers: {
          'retry-after': ['42']
        },
      );
      expect(e.retryAfter, const Duration(seconds: 42));
    });

    test('reads Retry-After as an HTTP date', () {
      final now = DateTime.utc(2026, 12, 18, 9);
      final at = HttpDate.format(now.add(const Duration(seconds: 30)));
      expect(
        ApiException.parseRetryAfter({
          'Retry-After': [at]
        }, now: now),
        const Duration(seconds: 30),
      );
      expect(ApiException.parseRetryAfter({}), isNull);
      expect(
          ApiException.parseRetryAfter({
            'retry-after': ['soon']
          }),
          isNull);
    });
  });

  group('transport failures', () {
    final request = RequestOptions(path: 'me');

    test('connection errors are network failures', () {
      final e = ApiException.fromDioException(DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
          error: const SocketException('down')));
      expect(e.kind, ApiErrorKind.network);
      expect(e.code, 'network_error');
    });

    test('timeouts', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.sendTimeout,
      ]) {
        expect(
            ApiException.fromDioException(
                    DioException(requestOptions: request, type: type))
                .kind,
            ApiErrorKind.timeout);
      }
    });

    test('cancellation', () {
      expect(
          ApiException.fromDioException(DioException(
                  requestOptions: request, type: DioExceptionType.cancel))
              .kind,
          ApiErrorKind.cancelled);
    });

    test('unknown errors caused by sockets are network failures', () {
      expect(
          ApiException.fromDioException(DioException(
                  requestOptions: request,
                  error: const SocketException('reset')))
              .kind,
          ApiErrorKind.network);
    });
  });
}
