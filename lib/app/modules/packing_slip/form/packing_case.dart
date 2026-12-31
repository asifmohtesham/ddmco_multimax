import 'dart:math' as math;

import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart'
    show packingSlipCaseLabel;

/// One case, or a run of cases, of a Delivery Note: a Packing Slip.
class PackingCase {
  const PackingCase({
    required this.slip,
    required this.docstatus,
    required this.fromCaseNo,
    required this.toCaseNo,
    required this.qty,
    this.isOpen = false,
  });

  /// The slip's name.
  final String slip;
  final int docstatus;

  /// 0 when the slip has no case number.
  final int fromCaseNo;
  final int toCaseNo;
  final double qty;

  /// The one the form shows.
  final bool isOpen;

  /// How many cases the slip stands for; one without a number is one.
  int get count => fromCaseNo == 0 ? 1 : lastCaseNo - fromCaseNo + 1;

  int get lastCaseNo => math.max(fromCaseNo, toCaseNo);

  String get label =>
      packingSlipCaseLabel(slip, fromCaseNo == 0 ? null : fromCaseNo, toCaseNo);

  String get status => switch (docstatus) {
    0 => 'Draft',
    1 => 'Submitted',
    _ => 'Cancelled',
  };
}

/// The slips in [rows] in case order, with [open] as the form holds it: it may
/// be ahead of the server, new, or cancelled, which [rows] leaves out.
List<PackingCase> packingCases(List<PackingSlipRow> rows, PackingSlip? open) {
  final bySlip = <String, List<PackingSlipRow>>{};
  for (final row in rows) {
    if (row.slip != open?.name) (bySlip[row.slip] ??= []).add(row);
  }
  return [
    for (final MapEntry(key: slip, value: rows) in bySlip.entries)
      PackingCase(
        slip: slip,
        docstatus: rows.first.docstatus,
        fromCaseNo: rows.first.fromCaseNo,
        toCaseNo: rows.first.toCaseNo,
        qty: rows.fold(0, (sum, row) => sum + row.qty),
      ),
    if (open != null)
      PackingCase(
        slip: open.name,
        docstatus: open.docstatus,
        fromCaseNo: open.fromCaseNo ?? 0,
        toCaseNo: open.toCaseNo ?? 0,
        qty: open.totalQty,
        isOpen: true,
      ),
  ]..sort((a, b) {
    final byCase = a.fromCaseNo.compareTo(b.fromCaseNo);
    return byCase != 0 ? byCase : a.slip.compareTo(b.slip);
  });
}
