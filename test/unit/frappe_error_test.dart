import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/utils/frappe_error.dart';

DioException _error(int status, Object? data) {
  final options = RequestOptions(path: '/api/resource/Stock Entry');
  return DioException.badResponse(
    statusCode: status,
    requestOptions: options,
    response: Response(
      requestOptions: options,
      statusCode: status,
      data: data,
    ),
  );
}

String _messages(List<Map<String, Object?>> messages) =>
    jsonEncode([for (final m in messages) jsonEncode(m)]);

String _link(String doctype, String label) =>
    '<a href="https://erp.domain.com/app/$doctype/x" '
    'style="font-weight: bold;">$label</a>';

final _shortage =
    '6.0 units of ${_link('item', 'Item 2001782: STRAPS REVERSIBLE HQ')} '
    'needed in ${_link('warehouse', 'Warehouse WH-DXB1 - KA')} on 30-12-2026 '
    '16:14:00 for ${_link('stock-entry', 'Stock Entry Material Transfer')} '
    'to complete the transaction.';

const _shortageText =
    '6.0 units of Item 2001782: STRAPS REVERSIBLE HQ needed in Warehouse '
    'WH-DXB1 - KA on 30-12-2026 16:14:00 for Stock Entry Material Transfer '
    'to complete the transaction.';

void main() {
  FrappeError read(Object error) => readFrappeError(error, 'Submit failed');

  test('a stock shortage keeps its whole sentence and its title', () {
    final result = read(_error(417, {
      'exception': 'erpnext.stock.stock_ledger.NegativeStockError: $_shortage',
      '_server_messages': _messages([
        {'message': _shortage, 'title': 'Insufficient Stock', 'indicator': 'red'},
      ]),
    }));
    expect(result.title, 'Insufficient Stock');
    expect(result.message, _shortageText);
  });

  test('the exception alone is not cut at a colon in the markup or text', () {
    final result = read(_error(417, {
      'exception': 'erpnext.stock.stock_ledger.NegativeStockError: $_shortage',
    }));
    expect(result.title, 'Submit failed');
    expect(result.message, _shortageText);
  });

  test('only an exception class is removed, not the start of a sentence', () {
    String message(String exception) =>
        read(_error(417, {'exception': exception})).message;
    expect(message('ValidationError: Row 1: Qty is required'),
        'Row 1: Qty is required');
    expect(message('Row 1: Qty is required'), 'Row 1: Qty is required');
  });

  test('several messages are separate bullets, without repeats', () {
    final result = read(_error(417, {
      '_server_messages': _messages([
        {'message': 'Value missing for: Company', 'title': 'Message'},
        {'message': 'Value missing for: <b>Purpose</b>'},
        {'message': 'Value missing for: Company'},
      ]),
    }));
    expect(result.title, 'Submit failed');
    expect(result.message,
        '• Value missing for: Company\n• Value missing for: Purpose');
  });

  test('lists, tables and line breaks stay on their own lines', () {
    final result = read(_error(417, {
      '_server_messages': _messages([
        {
          'message': 'Fix these rows:<ul>\n  <li>Row 1</li>\n  <li>Row 2</li>'
              '</ul>Then<br>save\n  again.<table><tr><td>A</td><td>5</td></tr>'
              '</table>',
        },
      ]),
    }));
    expect(result.message,
        'Fix these rows:\n• Row 1\n• Row 2\nThen\nsave again.\nA  5');
  });

  test('a server fault never shows its technical text', () {
    final result = read(_error(500, {
      'exception': "pymysql.err.OperationalError: (1205, 'Lock wait')",
    }));
    expect(result.message,
        'The server had a problem (OperationalError). Try again.');
    expect(read(_error(502, '<html>Bad gateway</html>')).message,
        'The server had a problem. Try again.');
  });

  test('read-only mode is a 503 whose message is meant for the user', () {
    final result = read(_error(503, {
      'exc_type': 'InReadOnlyMode',
      '_server_messages': _messages([
        {'message': 'Site is in read only mode.', 'title': 'In Read Only Mode'},
      ]),
    }));
    expect(result.text, 'In Read Only Mode\nSite is in read only mode.');
  });

  test('permission, missing and connection errors say what happened', () {
    expect(read(_error(403, {'exc_type': 'PermissionError'})).message,
        "You don't have permission to do this.");
    expect(read(_error(404, {'exc_type': 'DoesNotExistError'})).message,
        'The server could not find this record.');
    expect(
      read(DioException(
        requestOptions: RequestOptions(path: '/'),
        type: DioExceptionType.connectionError,
      )).message,
      'Could not reach the server. Check the connection and try again.',
    );
    expect(
      read(DioException(
        requestOptions: RequestOptions(path: '/'),
        type: DioExceptionType.receiveTimeout,
      )).message,
      'The server took too long to answer. It may still have done this, '
      'so refresh before you try again.',
    );
  });

  test("the app's own reasons are shown, internal faults are not", () {
    expect(read(Exception('Row 1. Choose a rack')).message,
        'Row 1. Choose a rack');
    for (final error in [
      StateError('bad'),
      Exception('Server Error: Traceback (most recent call last): x'),
      const FormatException('Unexpected character'),
    ]) {
      expect(read(error).message, 'Something went wrong. Try again.');
    }
  });

  test('unreadable bodies fall back to a plain sentence', () {
    expect(read(_error(417, {'_server_messages': '{broken'})).text,
        'Submit failed\nSomething went wrong. Try again.');
  });
}
