import 'package:dio/dio.dart';
import 'package:multimax/app/data/utils/frappe_server_messages.dart';

/// Whether the record is gone or no longer visible to this user.
bool crmNoAccess(Object error) =>
    error is DioException &&
    (error.response?.statusCode == 403 || error.response?.statusCode == 404);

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
