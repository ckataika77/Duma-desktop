import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

/// Where the Duma API lives: the hosted one, unless set with
/// `--dart-define=API_URL=…`, such as `http://localhost:8000`.
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://duma-api-production-hxg1l5.laravel.cloud',
);

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  const ApiException(this.status, this.message);

  /// Reads the API's `{message, code, errors?}` reply. A validation failure
  /// gives its first field error, which is the part someone can act on.
  factory ApiException.fromBody(int status, String body) {
    try {
      final j = jsonDecode(body) as Json;
      final errors = j['errors'];
      if (errors is Map && errors.isNotEmpty) {
        return ApiException(
            status, (errors.values.first as List).first as String);
      }
      return ApiException(status, j['message'] as String);
    } catch (_) {
      return ApiException(status, 'Something went wrong. Please try again');
    }
  }

  final int status;
  final String message;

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

  /// Calls `/api/v1/[path]`. An empty reply gives an empty map. Throws
  /// [ApiException] for an error reply, and the usual IO or timeout exceptions
  /// when the server can't be reached.
  Future<Json> send(String method, String path, {Json? body, String? token}) =>
      _request(method, path, token,
          type: 'application/json',
          body: body == null ? null : utf8.encode(jsonEncode(body)));

  /// Posts [file] as the form field [field], with any other [fields].
  Future<Json> upload(String path, String field, UploadFile file,
      {Map<String, String> fields = const {}, String? token}) {
    final boundary = 'duma-${Random.secure().nextInt(1 << 32)}'
        '${DateTime.now().microsecondsSinceEpoch}';
    // Quotes and line breaks would end the header early.
    final name = file.name.replaceAll(RegExp(r'["\r\n]'), '_');
    final body = BytesBuilder();
    void text(String s) => body.add(utf8.encode(s));
    fields.forEach((k, v) => text('--$boundary\r\n'
        'Content-Disposition: form-data; name="$k"\r\n\r\n$v\r\n'));
    text('--$boundary\r\nContent-Disposition: form-data; name="$field"; '
        'filename="$name"\r\nContent-Type: application/octet-stream\r\n\r\n');
    body.add(file.bytes);
    text('\r\n--$boundary--\r\n');
    return _request('POST', path, token,
        type: 'multipart/form-data; boundary=$boundary',
        body: body.takeBytes(),
        limit: const Duration(minutes: 3));
  }

  Future<Json> _request(String method, String path, String? token,
      {required String type,
      List<int>? body,
      Duration limit = const Duration(seconds: 30)}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request =
          await client.openUrl(method, Uri.parse('$baseUrl/api/v1/$path'));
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
      final text = await response.transform(utf8.decoder).join().timeout(limit);
      if (response.statusCode < 200 || response.statusCode > 299) {
        throw ApiException.fromBody(response.statusCode, text);
      }
      return text.isEmpty ? {} : jsonDecode(text) as Json;
    } finally {
      client.close(force: true);
    }
  }
}
