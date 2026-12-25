import 'package:dio/dio.dart';
import 'package:multimax/app/data/utils/frappe_server_messages.dart';

/// Whether the record is gone or no longer visible to this user.
bool crmNoAccess(Object error) =>
    error is DioException &&
    (error.response?.statusCode == 403 || error.response?.statusCode == 404);

/// Whether the record changed on the server since it was read.
bool crmIsConflict(Object error) {
  if (error is! DioException) return false;
  final data = error.response?.data;
  return error.response?.statusCode == 409 ||
      (data is Map && '${data['exception']}'.contains('TimestampMismatchError'));
}

/// Whether the server may have done what was asked although no answer came.
bool crmMayBeDone(Object error) =>
    error is DioException &&
    error.response == null &&
    error.type != DioExceptionType.connectionError &&
    error.type != DioExceptionType.connectionTimeout;

/// What to tell the user about [error]: the server's own words when it sent
/// any, because they name the field or rule at fault.
String crmErrorText(Object error) {
  if (error is! DioException) return 'Something went wrong. Try again.';
  final response = error.response;
  if (response == null) {
    return 'No answer from the server. Check your connection and try again.';
  }
  final data = response.data;
  final said = data is Map ? serverMessageText(data['_server_messages']) : null;
  if (said != null) return said;
  return switch (response.statusCode) {
    403 => 'You do not have access to this.',
    404 => 'This no longer exists.',
    _ => 'The server could not do this. Try again.',
  };
}

/// As [crmErrorText], for a new record. Without an answer it may exist, and
/// sending it again would make a second one.
String crmCreateErrorText(Object error) => crmMayBeDone(error)
    ? 'No answer from the server. This may already be saved: check the '
          'list before you save again.'
    : crmErrorText(error);
