import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/packing_slip_provider.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/shared/pos_upload/packing_slip_loader.dart';

import '../helpers/auth_fakes.dart';

class _Api extends FakeApiProvider {
  final requests =
      <
        ({
          String doctype,
          List<String>? fields,
          Map<String, dynamic>? filters,
          int limit,
          String orderBy,
        })
      >[];
  Future<Response> Function(List<String> fields) answer = (_) async =>
      jsonResponse({'data': []});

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
  }) {
    requests.add((
      doctype: doctype,
      fields: fields,
      filters: filters,
      limit: limit,
      orderBy: orderBy,
    ));
    return answer(fields!);
  }
}

void main() {
  late _Api api;

  setUp(() {
    api = _Api();
    Get.put<ApiProvider>(api);
    Get.put(PackingSlipProvider());
  });
  tearDown(Get.reset);

  group('getSlipRows', () {
    test('one request for all slips that are not cancelled', () async {
      api.answer = (_) async => jsonResponse({
        'data': [
          {'name': 'S2', 'docstatus': 0, 'from_case_no': 2, 'idx': 1},
          {'name': 'S1', 'docstatus': 1, 'from_case_no': 1, 'idx': 2},
          {'name': 'S1', 'docstatus': 1, 'from_case_no': 1, 'idx': 1},
        ],
      });
      final read = await PackingSlipProvider().getSlipRows('DN-1');

      final request = api.requests.single;
      expect(request.doctype, 'Packing Slip');
      expect(request.filters, {
        'delivery_note': 'DN-1',
        'docstatus': ['<', 2],
      });
      expect(request.fields, containsAll(['items.dn_detail', 'items.qty']));
      expect((request.limit, request.orderBy), (0, 'from_case_no asc'));
      expect(
        [for (final row in read.rows!) (row.slip, row.idx)],
        [('S1', 1), ('S1', 2), ('S2', 1)],
      );
    });

    test('no permission is not a failure and is not asked twice', () async {
      api.answer = (_) => throw httpError(403);
      final read = await PackingSlipProvider().getSlipRows('DN-1');
      expect((read.rows, read.failed), (null, false));
      expect(api.requests, hasLength(1));
    });

    test('a site without the country field is read without it', () async {
      api.answer = (fields) async =>
          fields.contains('items.custom_country_of_origin')
          ? throw httpError(417)
          : jsonResponse({
              'data': [
                {'name': 'S1', 'docstatus': 1},
              ],
            });
      final read = await PackingSlipProvider().getSlipRows('DN-1');
      expect(read.rows, hasLength(1));
      expect(api.requests, hasLength(2));
    });

    test('an error or an odd answer is a failure', () async {
      api.answer = (_) => throw httpError(500);
      expect((await PackingSlipProvider().getSlipRows('DN-1')).failed, isTrue);
      api.answer = (_) async => jsonResponse('<html>');
      expect((await PackingSlipProvider().getSlipRows('DN-1')).failed, isTrue);
    });
  });

  group('PackingSlipLoader', () {
    late PackingSlipLoader loader;
    setUp(() => loader = PackingSlipLoader());
    tearDown(() => loader.dispose());

    test(
      'reads again when a slip of its note changes, not of another',
      () async {
        await loader.load('DN-1');
        expect(api.requests, hasLength(1));

        PackingSlipProvider.notifyChanged('DN-2');
        await pumpEventQueue();
        expect(api.requests, hasLength(1));

        PackingSlipProvider.notifyChanged('DN-1');
        expect(
          loader.isLoading.value,
          isFalse,
          reason: 'figures stay on screen',
        );
        await pumpEventQueue();
        expect(api.requests, hasLength(2));
      },
    );

    test('changes during a request cause one more, not one each', () async {
      final first = Completer<Response>();
      api.answer = (_) => first.future;
      final loading = loader.load('DN-1');
      expect(loader.isLoading.value, isTrue);
      for (var i = 0; i < 5; i++) {
        PackingSlipProvider.notifyChanged('DN-1');
      }
      await pumpEventQueue();
      expect(api.requests, hasLength(1));
      first.complete(jsonResponse({'data': []}));
      await loading;
      expect(api.requests, hasLength(2));
      expect(loader.isLoading.value, isFalse);
    });

    test('an answer for a note that was left is dropped', () async {
      final first = Completer<Response>();
      api.answer = (_) => first.future;
      final loading = loader.load('DN-1');
      loader.clear();
      first.complete(jsonResponse({'data': []}));
      await loading;
      expect(loader.rows.value, isNull);
      expect(loader.isLoading.value, isFalse);
    });

    test('is silent once disposed', () async {
      await loader.load('DN-1');
      loader.dispose();
      PackingSlipProvider.notifyChanged('DN-1');
      await pumpEventQueue();
      expect(api.requests, hasLength(1));
    });
  });

  test('buildPackingSlips takes the POS line from the Delivery Note row', () {
    final note = DeliveryNote.fromJson({
      'name': 'DN-1',
      'docstatus': 0,
      'items': [
        {
          'name': 'row-a',
          'item_code': 'A',
          'custom_invoice_serial_number': '3',
          'custom_variant_of': 'V',
        },
      ],
    });
    PackingSlipRow row(String slip, int from, int to, String dnDetail) =>
        PackingSlipRow(
          slip: slip,
          docstatus: 0,
          fromCaseNo: from,
          toCaseNo: to,
          dnDetail: dnDetail,
          qty: 5,
          itemCode: 'A',
          countryOfOrigin: 'India',
        );
    final slips = PosUploadFormController.buildPackingSlips(
      rows: [
        row('S1', 1, 1, 'row-a'),
        row('S1', 1, 1, 'gone'),
        row('S2', 2, 4, 'row-a'),
      ],
      note: note,
    );
    expect([for (final s in slips) s.name], ['S1', 'S2']);
    final items = slips.first.items;
    expect(items.first.customInvoiceSerialNumber, '3');
    expect(items.first.customVariantOf, 'V');
    expect(items.first.customCountryOfOrigin, 'India');
    expect(items.last.customInvoiceSerialNumber, isNull);
    expect(slips.first.totalQty, 10);
  });

  test('a slip is named by its cases', () {
    expect(packingSlipCaseLabel('S1', 1, 1), 'Case 1');
    expect(packingSlipCaseLabel('S1', 1, null), 'Case 1');
    expect(packingSlipCaseLabel('S1', 3, 6), 'Cases 3–6');
    expect(packingSlipCaseLabel('S1', null, null), 'S1');
  });
}
