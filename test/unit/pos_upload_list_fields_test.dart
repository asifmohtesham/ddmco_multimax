import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/providers/api_provider.dart';

Response _ok(String path) => Response(
  requestOptions: RequestOptions(path: path),
  statusCode: 200,
  data: {'data': <Map<String, dynamic>>[]},
);

DioException _rejected(int? status) {
  final options = RequestOptions(path: '/api/resource/POS Upload');
  return status == null
      ? DioException.connectionError(requestOptions: options, reason: 'offline')
      : DioException.badResponse(
          statusCode: status,
          requestOptions: options,
          response: Response(requestOptions: options, statusCode: status),
        );
}

/// A site whose POS Upload lacks `total_stock_qty` when [hasField] is false,
/// and `customer_link` when [hasLink] is false: naming either fails with
/// [status].
class _Api extends ApiProvider {
  _Api({required this.hasField, this.hasLink = true, this.status = 500});

  bool hasField;
  bool hasLink;
  final int status;
  final requested = <List<String>>[];

  @override
  Future<Response> getDocumentList(
    String doctype, {
    int limit = 20,
    int limitStart = 0,
    List<String>? fields,
    String? groupBy = '',
    Map<String, dynamic>? filters,
    List<List<dynamic>>? filterTuples,
    Map<String, dynamic>? orFilters,
    List<List<dynamic>>? orFilterTuples,
    String orderBy = 'modified desc',
  }) async {
    expect(doctype, 'POS Upload');
    requested.add(fields!);
    if (!hasField && fields.contains('total_stock_qty')) throw _rejected(status);
    if (!hasLink && fields.contains('customer_link')) throw _rejected(status);
    return _ok('/api/resource/$doctype');
  }
}

void main() {
  group('ApiProvider.withOptionalListField', () {
    Future<(List<bool>, List<bool>)> run(
      bool? known,
      Object? Function(bool withField) answer,
    ) async {
      final asked = <bool>[];
      final remembered = <bool>[];
      try {
        await ApiProvider.withOptionalListField(
          known: known,
          remember: remembered.add,
          request: (withField) async {
            asked.add(withField);
            final result = answer(withField);
            if (result is DioException) throw result;
            return _ok('/');
          },
        );
      } on DioException {
        // Asserted by the caller through [asked]/[remembered].
      }
      return (asked, remembered);
    }

    test('unknown + accepted: one request, remembers the field', () async {
      final (asked, remembered) = await run(null, (_) => null);
      expect(asked, [true]);
      expect(remembered, [true]);
    });

    for (final status in [400, 417, 500]) {
      test('unknown + rejected ($status): retries without, remembers', () async {
        final (asked, remembered) =
            await run(null, (withField) => withField ? _rejected(status) : null);
        expect(asked, [true, false]);
        expect(remembered, [false]);
      });
    }

    for (final status in [null, 401, 403, 404, 429, 502, 503]) {
      test('unknown + $status: rethrown, no retry, nothing remembered', () async {
        final (asked, remembered) = await run(null, (_) => _rejected(status));
        expect(asked, [true]);
        expect(remembered, isEmpty);
      });
    }

    test('failed retry is rethrown and nothing remembered', () async {
      final (asked, remembered) = await run(null, (_) => _rejected(500));
      expect(asked, [true, false]);
      expect(remembered, isEmpty);
    });

    test('known false: asks without the field only', () async {
      final (asked, remembered) = await run(false, (_) => null);
      expect(asked, [false]);
      expect(remembered, isEmpty);
    });

    test('known true: never retries', () async {
      final (asked, remembered) = await run(true, (_) => _rejected(500));
      expect(asked, [true]);
      expect(remembered, isEmpty);
    });
  });

  group('ApiProvider.getPosUploadList', () {
    const base = ['name', 'customer', 'date', 'modified', 'status', 'total_qty'];

    test('new site: asks for total_stock_qty and customer_link every page',
        () async {
      final api = _Api(hasField: true);
      await api.getPosUploadList(fields: base);
      await api.getPosUploadList(fields: base, limitStart: 20);
      expect(api.requested, [
        [...base, 'total_stock_qty', 'customer_link'],
        [...base, 'total_stock_qty', 'customer_link'],
      ]);
    });

    test('site without the Customer link: learns it once, keeps the rest',
        () async {
      final api = _Api(hasField: true, hasLink: false);
      await api.getPosUploadList(fields: base);
      await api.getPosUploadList(fields: base, limitStart: 20);
      expect(api.requested, [
        [...base, 'total_stock_qty', 'customer_link'],
        [...base, 'customer_link'],
        [...base, 'total_stock_qty'],
        [...base, 'total_stock_qty'],
      ]);
    });

    test('a list without customer never asks for customer_link', () async {
      final api = _Api(hasField: true);
      await api.getPosUploads();
      expect(api.requested, [
        ['name', 'total_qty', 'total_stock_qty'],
      ]);
    });

    test('old site: rejected requests once per session, then old list',
        () async {
      final api = _Api(hasField: false, hasLink: false);
      await api.getPosUploadList(fields: base);
      await api.getPosUploadList(fields: base, limitStart: 20);
      await api.getPosUploads();
      expect(api.requested, [
        [...base, 'total_stock_qty', 'customer_link'],
        [...base, 'customer_link'],
        [...base, 'total_stock_qty'],
        base,
        base,
        ['name', 'total_qty'],
      ]);
    });

    test('changing site forgets what the old one answered', () async {
      final api = _Api(hasField: false, hasLink: false, status: 417);
      await api.getPosUploadList(fields: base);
      api.setBaseUrl('https://other.example');
      api.hasField = true;
      api.hasLink = true;
      api.requested.clear();
      await api.getPosUploadList(fields: base);
      expect(api.requested, [
        [...base, 'total_stock_qty', 'customer_link'],
      ]);
    });
  });
}
