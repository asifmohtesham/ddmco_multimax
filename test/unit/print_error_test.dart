import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/utils/print_error.dart';

DioException _error({
  int? status,
  Object? body,
  DioExceptionType type = DioExceptionType.badResponse,
}) => DioException(
  requestOptions: RequestOptions(path: ''),
  type: type,
  response: status == null
      ? null
      : Response(
          requestOptions: RequestOptions(path: ''),
          statusCode: status,
          data: body,
        ),
);

List<int> _bytes(Map body) => utf8.encode(jsonEncode(body));

PrintError _read(Object e) => readablePrintError(
  e,
  doctype: 'POS Upload',
  name: 'PU-1',
  format: 'Order Form',
);

void main() {
  test('a permission error in a bytes body', () {
    final e = _read(_error(status: 403, body: _bytes({'exc_type': 'PermissionError'})));
    expect(e.kind, PrintFailure.permission);
    expect(e.message, "You don't have permission to print POS Upload PU-1.");
  });

  test('a PermissionError with another status', () {
    final e = _read(_error(status: 417, body: _bytes({
      'exception': 'frappe.exceptions.PermissionError: no',
    })));
    expect(e.kind, PrintFailure.permission);
  });

  test('a missing print format', () {
    final e = _read(_error(status: 404, body: _bytes({'exc_type': 'DoesNotExistError'})));
    expect(e.kind, PrintFailure.formatMissing);
    expect(e.message, 'The print format "Order Form" no longer exists. Pick another.');
  });

  test("a validation error shows the server's own message", () {
    final messages = jsonEncode([
      jsonEncode({'message': 'Not allowed to print draft documents'}),
    ]);
    final e = _read(_error(status: 417, body: _bytes({
      'exc_type': 'ValidationError',
      '_server_messages': messages,
    })));
    expect(e.kind, PrintFailure.validation);
    expect(e.message, 'Not allowed to print draft documents');
  });

  test('a server failure', () {
    final e = _read(_error(status: 500, body: utf8.encode('<html>boom</html>')));
    expect(e.kind, PrintFailure.server);
    expect(e.message, startsWith('The server could not make the PDF.'));
  });

  test('a 200 that is not a PDF', () {
    final e = _read(const NotAPdfException());
    expect(e.kind, PrintFailure.server);
  });

  test('offline', () {
    final e = _read(_error(type: DioExceptionType.connectionError));
    expect(e.kind, PrintFailure.offline);
    expect(e.message, 'Could not reach the server. Check the connection and try again.');
  });

  test('a receive timeout', () {
    final e = _read(_error(type: DioExceptionType.receiveTimeout));
    expect(e.kind, PrintFailure.timeout);
    expect(e.message, 'The server took too long to make the PDF. Try again.');
  });

  test('anything else', () {
    expect(_read(StateError('x')).kind, PrintFailure.other);
  });

  test('decodeErrorBody tolerates every shape', () {
    expect(decodeErrorBody({'a': 1}), {'a': 1});
    expect(decodeErrorBody(utf8.encode('{"a":1}')), {'a': 1});
    expect(decodeErrorBody('{"a":1}'), {'a': 1});
    expect(decodeErrorBody(utf8.encode('<html>')), isEmpty);
    expect(decodeErrorBody(null), isEmpty);
  });
}
