import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

/// Where the Duma API lives: the server on this computer, for now. A build for
/// real users must name the hosted one with `--dart-define=API_URL=https://…`.
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://localhost:8000',
);

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  const ApiException(
    this.status,
    this.message, {
    this.code = '',
    this.retryAfter,
  });

  /// Reads the API's `{message, code, errors?}` reply. A validation failure
  /// gives its first field error, which is the part someone can act on. Errors
  /// that aren't text leave the message to speak for them.
  factory ApiException.fromBody(
    int status,
    String body, {
    Duration? retryAfter,
  }) {
    var message = 'Something went wrong. Please try again';
    var code = '';
    try {
      final j = jsonDecode(body) as Json;
      code = j['code'] as String? ?? '';
      final errors = j['errors'];
      final first =
          errors is Map && errors.isNotEmpty ? errors.values.first : null;
      final problem = first is List && first.isNotEmpty ? first.first : null;
      message = problem is String ? problem : j['message'] as String;
    } catch (_) {
      // Not the API's own reply, such as a page from a proxy.
    }
    return ApiException(status, message, code: code, retryAfter: retryAfter);
  }

  final int status;
  final String message;

  /// The API's name for the reason, such as `stale_resource`.
  final String code;

  /// How long the API asked to wait, when it had too many requests.
  final Duration? retryAfter;

  /// Someone else changed the record first, so nothing was saved.
  bool get stale => code == 'stale_resource';

  /// Another account already has the number or email that was sent.
  bool get contactTaken =>
      status == 422 && message.contains('already been taken');

  /// The session can't be used any more.
  bool get endsSession =>
      status == 401 || code == 'account_suspended' || code == 'account_closed';

  @override
  String toString() => 'ApiException($status): $message';
}

/// What to tell the user when a request fails.
String apiErrorText(Object error) {
  if (error is ApiException) return error.message;
  if (error is IOException || error is TimeoutException) {
    return 'Can’t reach DumaBuy. Check your connection and try again';
  }
  debugPrint('Unexpected error: $error');
  return 'Something went wrong. Please try again';
}

/// A file the user picked to upload.
class UploadFile {
  const UploadFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

class Api {
  const Api({this.baseUrl = apiUrl});
  final String baseUrl;

  /// The server's name when it is on this computer or network, so a test build
  /// is never mistaken for the real thing. Null for a hosted one.
  String? get localHost {
    final uri = Uri.parse(baseUrl);
    return uri.scheme == 'https' ? null : uri.host;
  }

  /// Calls `/api/v1/[path]`. An empty reply gives an empty map. Throws
  /// [ApiException] for an error reply, and the usual IO or timeout exceptions
  /// when the server can't be reached.
  ///
  /// A read the API was too busy for is tried once more when the wait it asks
  /// for is short. Changes never are.
  Future<Json> send(
    String method,
    String path, {
    Json? body,
    String? token,
  }) async {
    Future<Json> request() => _request(
      method,
      path,
      token,
      type: 'application/json',
      body: body == null ? null : utf8.encode(jsonEncode(body)),
    );
    try {
      return await request();
    } on ApiException catch (e) {
      final wait = e.retryAfter;
      if (method != 'GET' || wait == null || wait.inSeconds > 10) rethrow;
      await Future<void>.delayed(wait);
      return request();
    }
  }

  /// Posts [file] as the form field [field], with any other [fields].
  Future<Json> upload(
    String path,
    String field,
    UploadFile file, {
    Map<String, String> fields = const {},
    String? token,
  }) {
    final boundary =
        'duma-${Random.secure().nextInt(1 << 32)}'
        '${DateTime.now().microsecondsSinceEpoch}';
    // Quotes and line breaks would end the header early.
    final name = file.name.replaceAll(RegExp(r'["\r\n]'), '_');
    final body = BytesBuilder();
    void text(String s) => body.add(utf8.encode(s));
    fields.forEach(
      (k, v) => text(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="$k"\r\n\r\n$v\r\n',
      ),
    );
    text(
      '--$boundary\r\nContent-Disposition: form-data; name="$field"; '
      'filename="$name"\r\nContent-Type: application/octet-stream\r\n\r\n',
    );
    body.add(file.bytes);
    text('\r\n--$boundary--\r\n');
    return _request(
      'POST',
      path,
      token,
      type: 'multipart/form-data; boundary=$boundary',
      body: body.takeBytes(),
      limit: const Duration(minutes: 3),
    );
  }

  /// Gets a file. Throws what [send] throws.
  Future<Uint8List> download(String path, {String? token}) => _exchange(
    'GET',
    path,
    token,
    type: 'application/json',
    limit: const Duration(minutes: 3),
  );

  Future<Json> _request(
    String method,
    String path,
    String? token, {
    required String type,
    List<int>? body,
    Duration limit = const Duration(seconds: 30),
  }) async {
    final reply = await _exchange(
      method,
      path,
      token,
      type: type,
      body: body,
      limit: limit,
    );
    return reply.isEmpty ? {} : jsonDecode(utf8.decode(reply)) as Json;
  }

  Future<Uint8List> _exchange(
    String method,
    String path,
    String? token, {
    required String type,
    List<int>? body,
    required Duration limit,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.openUrl(
        method,
        Uri.parse('$baseUrl/api/v1/$path'),
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, type);
        request.contentLength = body.length;
        request.add(body);
      }
      final response = await request.close().timeout(limit);
      final reply = BytesBuilder(copy: false);
      await response.forEach(reply.add).timeout(limit);
      if (response.statusCode < 200 || response.statusCode > 299) {
        final wait = response.statusCode == 429
            ? int.tryParse(
                response.headers.value(HttpHeaders.retryAfterHeader) ?? '',
              )
            : null;
        throw ApiException.fromBody(
          response.statusCode,
          utf8.decode(reply.takeBytes(), allowMalformed: true),
          retryAfter: wait == null ? null : Duration(seconds: wait),
        );
      }
      return reply.takeBytes();
    } finally {
      client.close(force: true);
    }
  }
}
