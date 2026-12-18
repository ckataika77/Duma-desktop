import 'api_exception.dart';

/// User-facing text for a failed request, by kind. The backend's own
/// message is used where it is written for people (validation, conflicts
/// such as `item_not_draft`); never a stack trace or raw exception.
String describeError(Object error) {
  if (error is! ApiException) return 'Something went wrong. Try again.';
  if (error.isStaleResource) {
    return 'Someone else changed this while you were editing. Reload to '
        'see the latest version, then make your change again.';
  }
  return switch (error.kind) {
    ApiErrorKind.forbidden =>
      'Your role in this restaurant does not allow this.',
    ApiErrorKind.notFound =>
      'This no longer exists. It may have been deleted by someone else.',
    ApiErrorKind.rateLimited => 'Too many requests. Wait a moment and try again.',
    ApiErrorKind.network => 'No connection to Duma. Check your internet and try again.',
    ApiErrorKind.timeout => 'Duma took too long to answer. Try again.',
    ApiErrorKind.server => 'Duma had a problem. Try again in a moment.',
    _ => error.message,
  };
}

/// Field errors from a 422 response, keyed by the API field name with only
/// its first message (`variants.0.price_minor` stays as is).
Map<String, String> fieldErrorsOf(Object error) => error is ApiException
    ? {
        for (final e in error.fieldErrors.entries)
          if (e.value.isNotEmpty) e.key: e.value.first,
      }
    : const {};
