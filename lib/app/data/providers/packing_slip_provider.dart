// app/data/providers/packing_slip_provider.dart
import 'package:dio/dio.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/providers/api_provider.dart';

/// The rows of a Delivery Note's Packing Slips.
class PackingSlipRows {
  const PackingSlipRows(List<PackingSlipRow> this.rows) : failed = false;

  /// The user may not read Packing Slips.
  const PackingSlipRows.denied() : rows = null, failed = false;

  /// The request did not work; trying again may help.
  const PackingSlipRows.failed() : rows = null, failed = true;

  /// Null when they could not be read.
  final List<PackingSlipRow>? rows;
  final bool failed;
}

class PackingSlipProvider {
  final ApiProvider _apiProvider = Get.find<ApiProvider>();

  // 'status' intentionally omitted — it is a virtual field on Packing Slip
  // and causes a Frappe FieldError when requested via getDocumentList.
  // The model derives status from docstatus in fromJson().
  static const List<String> _listFields = [
    'name',
    'delivery_note',
    'modified',
    'creation',
    'docstatus',
    'custom_po_no',
    'from_case_no',
    'to_case_no',
    'owner',
  ];

  Future<Response> getPackingSlips({
    int limit = 20,
    int limitStart = 0,
    Map<String, dynamic>? filters,
    String orderBy = 'creation desc',
  }) async {
    return _apiProvider.getDocumentList(
      'Packing Slip',
      limit: limit,
      limitStart: limitStart,
      filters: filters,
      orderBy: orderBy,
      fields: _listFields,
    );
  }

  /// Told whenever a slip of a Delivery Note is saved, or found changed on the
  /// server, so that open overviews of that note can read their figures again.
  static final changes = Rxn<({String deliveryNote, int revision})>();

  static void notifyChanged(String deliveryNote) {
    if (deliveryNote.isEmpty) return;
    changes.value = (
      deliveryNote: deliveryNote,
      revision: (changes.value?.revision ?? 0) + 1,
    );
  }

  static const _rowFields = [
    'name',
    'docstatus',
    'creation',
    'from_case_no',
    'to_case_no',
    'items.idx',
    'items.dn_detail',
    'items.qty',
    'items.item_code',
    'items.item_name',
  ];

  /// Every row of [deliveryNote]'s slips that are not cancelled, in case order,
  /// in one request. Never throws: the overviews then fall back on the Delivery
  /// Note's own `packed_qty`.
  Future<PackingSlipRows> getSlipRows(String deliveryNote) async {
    Future<PackingSlipRows> read(List<String> fields) async {
      final response = await _apiProvider.getDocumentList(
        'Packing Slip',
        fields: fields,
        filters: {
          'delivery_note': deliveryNote,
          'docstatus': ['<', 2],
        },
        orderBy: 'from_case_no asc',
        limit: 0,
      );
      final data = response.data is Map ? response.data['data'] : null;
      if (response.statusCode == 403) return const PackingSlipRows.denied();
      if (response.statusCode != 200 || data is! List) {
        return const PackingSlipRows.failed();
      }
      final rows = [
        for (final row in data)
          PackingSlipRow.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
      rows.sort((a, b) {
        for (final order in [
          a.fromCaseNo.compareTo(b.fromCaseNo),
          a.slip.compareTo(b.slip),
        ]) {
          if (order != 0) return order;
        }
        return a.idx.compareTo(b.idx);
      });
      return PackingSlipRows(rows);
    }

    PackingSlipRows refused(DioException error) =>
        error.response?.statusCode == 403
        ? const PackingSlipRows.denied()
        : const PackingSlipRows.failed();

    try {
      return await read([..._rowFields, 'items.custom_country_of_origin']);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == null || status == 401 || status == 403) {
        return refused(error);
      }
      // A site without that custom field refuses the whole request.
      try {
        return await read(_rowFields);
      } on DioException catch (error) {
        return refused(error);
      } catch (_) {
        return const PackingSlipRows.failed();
      }
    } catch (_) {
      return const PackingSlipRows.failed();
    }
  }

  Future<Response> getPackingSlip(String name) async {
    return _apiProvider.getDocument('Packing Slip', name);
  }

  // ── Search helpers for filter pickers ─────────────────────────────────────

  /// Delivery Notes for the DN picker (draft + submitted only).
  /// Sorted by creation desc so the newest DNs appear first on initial open.
  Future<Response> searchDeliveryNotes(String query) async {
    return _apiProvider.getDocumentList(
      'Delivery Note',
      filters: {
        'name': ['like', '%$query%'],
        'docstatus': ['<', 2],
      },
      fields: ['name', 'customer', 'po_no'],
      limit: 20,
      orderBy: 'creation desc',
    );
  }

  /// Unique PO numbers recorded on existing Packing Slips.
  Future<Response> searchPONumbers(String query) async {
    return _apiProvider.getDocumentList(
      'Packing Slip',
      filters: {
        'custom_po_no': ['like', '%$query%'],
      },
      fields: ['custom_po_no'],
      limit: 30,
      orderBy: 'custom_po_no asc',
    );
  }
}
