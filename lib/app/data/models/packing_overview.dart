import 'dart:math' as math;

import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';

/// One row of a Packing Slip together with its slip's header, as the list
/// request returns it (see `PackingSlipProvider.getSlipRows`).
class PackingSlipRow {
  const PackingSlipRow({
    required this.slip,
    required this.docstatus,
    this.creation = '',
    this.fromCaseNo = 0,
    this.toCaseNo = 0,
    this.dnDetail,
    this.qty = 0,
    this.idx = 0,
    this.itemCode = '',
    this.itemName = '',
    this.countryOfOrigin,
  });

  final String slip;
  final int docstatus;
  final String creation;

  /// 0 when the slip has no case number.
  final int fromCaseNo;
  final int toCaseNo;

  /// The Delivery Note row this row packs: the only link that is always right.
  final String? dnDetail;

  /// In the Delivery Note row's UOM; for a slip of several cases, their total.
  final double qty;
  final int idx;
  final String itemCode;
  final String itemName;
  final String? countryOfOrigin;

  factory PackingSlipRow.fromJson(Map<String, dynamic> json) => PackingSlipRow(
    slip: json['name']?.toString() ?? '',
    docstatus: _int(json['docstatus']),
    creation: json['creation']?.toString() ?? '',
    fromCaseNo: _int(json['from_case_no']),
    toCaseNo: _int(json['to_case_no']),
    dnDetail: json['dn_detail']?.toString(),
    qty: _double(json['qty']),
    idx: _int(json['idx']),
    itemCode: json['item_code']?.toString() ?? '',
    itemName: json['item_name']?.toString() ?? '',
    countryOfOrigin: json['custom_country_of_origin']?.toString(),
  );

  /// Every case the slip covers: 3 to 6 is 3, 4, 5, 6.
  List<int> get cases => fromCaseNo == 0
      ? const []
      : [
          for (var no = fromCaseNo; no <= math.max(toCaseNo, fromCaseNo); no++)
            no,
        ];

  static double _double(Object? value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
  static int _int(Object? value) => _double(value).toInt();
}

enum PackingStatus { notPacked, packing, partPacked, packed, over }

/// What one Packing Slip holds of a POS Upload line.
class PackingLineSlip {
  const PackingLineSlip({
    required this.slip,
    required this.cases,
    required this.qty,
    required this.draft,
  });

  final String slip;

  /// The slip's case numbers, ascending; empty when it has none.
  final List<int> cases;

  /// Of this line, in its stock UOM. The total for the slip: a slip of several
  /// cases does not say how much is in each.
  final double qty;
  final bool draft;
}

/// What is wrong with a POS Upload line on its Delivery Note, as the Desk
/// Validate dialog names it.
enum LineProblem { missing, checkUom, over, short, checkBuckles }

/// How far one POS Upload line is: on the Delivery Note, and in Packing Slips.
class PackingLine {
  const PackingLine({
    required this.dnQty,
    required this.packed,
    required this.draft,
    required this.cases,
    required this.status,
    required this.unclear,
    required this.onNote,
    this.slips = const [],
    this.ordered = 0,
    this.picked = 0,
    this.whole = 0,
    this.problem,
    this.checkBuckles = false,
    this.halfCounted = false,
  });

  /// The line's own quantity.
  final double ordered;

  /// How much of [ordered] is on the note, never more than that. A strap
  /// without its buckle counts half; 0 while [unclear].
  final double picked;

  /// What packing is measured against: the whole line while the note is a
  /// draft, so that a half picked line never reads as fully packed; DN Qty
  /// once it is submitted.
  final double whole;

  /// Null when the line is as it should be.
  final LineProblem? problem;

  /// Straps and buckles differ. Also set when [problem] is another one.
  final bool checkBuckles;

  /// [picked] is lower than the quantity on the note, for want of buckles.
  final bool halfCounted;

  /// Over (positive) or short of (negative) [ordered].
  double get difference => PackingOverview._round(dnQty - ordered);

  /// [packed] and [draft], cut off at [whole]: a line that is over never hides
  /// one that is short.
  double get packedOfWhole => math.min(packed, whole);
  double get draftOfWhole =>
      PackingOverview._round(math.min(draft, whole - packedOfWhole));

  /// More in slips than on the note.
  double get overDnQty =>
      math.max(0, PackingOverview._round(packed + draft - dnQty));

  /// The slips holding this line, in case order.
  final List<PackingLineSlip> slips;

  /// What [packed] is measured against, in the line's stock UOM and without
  /// Buckles, Loops and Tags.
  final double dnQty;

  /// In submitted slips.
  final double packed;

  /// In draft slips, while the Delivery Note is a draft.
  final double draft;

  /// Distinct case numbers, ascending. Empty when the slips are not readable.
  final List<int> cases;
  final PackingStatus status;

  /// A Delivery Note row's UOM cannot be compared with the line's, so the
  /// quantities mean nothing.
  final bool unclear;

  /// Whether the Delivery Note has a counted row for this line.
  final bool onNote;

  /// "Case 2", "4 cases: 1–4", or null without any.
  String? get casesLabel => switch (cases.length) {
    0 => null,
    1 => 'Case ${cases.single}',
    final count => '$count cases: ${PackingOverview.ranges(cases)}',
  };
}

/// What the Packing Slips of a Delivery Note hold, against its POS Upload.
///
/// The Dart twin of `pos_check_compute`, `pos_check_packing`,
/// `pos_check_ranges` and `pos_check_packing_summary` in the Desk Client
/// Scripts (`erp-scripts`, `Delivery Note-Variant Of.js`). Change them
/// together; the rules are in `docs/packing_slip_overviews_analysis.md`.
class PackingOverview {
  const PackingOverview._({
    required this.lines,
    required Map<String, _RowPacking> byNoteRow,
    required this.packed,
    required this.draft,
    required this.total,
    required this.slipsRead,
    required this.slipNames,
    required this.cases,
    required this.sharedCases,
    required this.unmatchedRows,
    required this.ignoredDrafts,
    required this.orphanRows,
    required this.status,
    required this.anyDraftSlip,
  }) : _byNoteRow = byNoteRow;

  /// By the POS Upload line's row number.
  final Map<int, PackingLine> lines;
  final Map<String, _RowPacking> _byNoteRow;

  /// What is packed of one Delivery Note row, in that row's own UOM.
  ({double packed, double draft}) ofRow(DeliveryNoteItem row) {
    if (!slipsRead) return (packed: row.packedQty ?? 0, draft: 0);
    final own = _byNoteRow[row.name];
    return (packed: _round(own?.packed ?? 0), draft: _round(own?.draft ?? 0));
  }

  final double packed;
  final double draft;

  /// DN Qty of all lines.
  final double total;

  /// False when the slips could not be read: [packed] then comes from the
  /// Delivery Note's own `packed_qty`, and drafts and cases are unknown.
  final bool slipsRead;

  /// The slips counted, in case order.
  final List<String> slipNames;
  final List<int> cases;

  /// Case numbers that more than one slip uses.
  final List<int> sharedCases;

  /// Slip rows whose Delivery Note row is gone.
  final int unmatchedRows;

  /// Draft slips left out because the note is submitted: they can never be
  /// submitted themselves.
  final int ignoredDrafts;

  /// Delivery Note rows that belong to no POS Upload line.
  final int orphanRows;
  final PackingStatus status;

  /// Whether a counted slip is a draft, even one that packs no line.
  final bool anyDraftSlip;

  double _sum(double Function(PackingLine) value) =>
      _round(lines.values.fold(0, (total, line) => total + value(line)));

  /// The order as a whole, line by line (see [PackingLine]).
  double get ordered => _sum((line) => line.ordered);
  double get picked => _sum((line) => line.picked);
  double get whole => _sum((line) => line.whole);
  double get packedOfWhole => _sum((line) => line.packedOfWhole);
  double get draftOfWhole => _sum((line) => line.draftOfWhole);

  /// Whether a line or row needs a look before the note can be submitted.
  bool get toCheck =>
      orphanRows > 0 ||
      status == PackingStatus.over ||
      lines.values.any((line) => line.problem != null);

  /// Nothing was packed at all. Old submitted notes are like this too, so it
  /// is not the same as "not packed".
  bool get hasNoSlips => slipsRead && slipNames.isEmpty;

  /// BOM components: shown beside their line, not counted towards it.
  static const componentGroups = {'Buckles', 'Loops', 'Tags'};

  /// Whether [itemGroup] is a BOM component. An unknown group is not.
  static bool isComponentGroup(String? itemGroup) =>
      componentGroups.contains(itemGroup);

  /// Whether rows of these groups share one picking limit on a POS Upload line.
  /// Buckles, loops and tags each have the line's quantity to themselves; all
  /// other rows are the goods.
  static bool sharesLimit(String? a, String? b) =>
      isComponentGroup(a) || isComponentGroup(b) ? a == b : true;

  /// A document with nothing but buckles, loops and tags sells them as the
  /// goods. Decided for the whole document, not per line, so a belt line
  /// holding only its buckle has nothing on the note.
  static bool sellsComponents(Iterable<DeliveryNoteItem> rows) =>
      rows.every((row) => row.itemCode.isEmpty || _isComponent(row));

  /// Whether [row] counts towards the POS Upload line [idx].
  static bool _countsOn(int idx, DeliveryNoteItem row, bool sellsComponents) =>
      row.itemCode.isNotEmpty &&
      _serial(row) == idx &&
      (sellsComponents || !_isComponent(row));

  /// What [rows] put on [pos], in its stock UOM, for DN Qty and the picking
  /// limit. If one row's UOM cannot be compared, the line's rows are added up
  /// as they are.
  static double lineQty(
    PosUploadItem pos,
    Iterable<DeliveryNoteItem> rows, {
    required bool sellsComponents,
  }) {
    var total = 0.0, asEntered = 0.0;
    var unclear = false;
    for (final row in rows) {
      if (!_countsOn(pos.idx, row, sellsComponents)) continue;
      final qty = _inLineUom(pos, row);
      if (qty == null) unclear = true;
      total += qty ?? 0;
      asEntered += row.qty;
    }
    return _round(unclear ? asEntered : total);
  }

  /// The slip rows that count: submitted ones, and drafts only while the
  /// Delivery Note is a draft. Cancelled ones never.
  static List<PackingSlipRow> counted(
    List<PackingSlipRow> slips,
    int noteDocstatus,
  ) => [
    for (final row in slips)
      if (row.docstatus == 1 || (row.docstatus == 0 && noteDocstatus == 0)) row,
  ];

  /// [slips] is null when they could not be read.
  factory PackingOverview.compute({
    required List<PosUploadItem> posItems,
    required List<DeliveryNoteItem> noteItems,
    required List<PackingSlipRow>? slips,
    required int noteDocstatus,
  }) {
    final rows = [
      for (final row in noteItems)
        if (row.itemCode.isNotEmpty) row,
    ];
    final onlyComponents = sellsComponents(rows);
    final countedRows = counted(slips ?? const [], noteDocstatus);

    final byNoteRow = <String, _RowPacking>{};
    final casesOfSlip = <String, List<int>>{};
    for (final row in countedRows) {
      final own = byNoteRow.putIfAbsent(row.dnDetail ?? '', _RowPacking.new);
      if (row.docstatus == 1) {
        own.packed += row.qty;
      } else {
        own.draft += row.qty;
      }
      own.cases.addAll(row.cases);
      (own.slips[row.slip] ??= _SlipShare(row.docstatus != 1, row.cases)).qty +=
          row.qty;
      casesOfSlip.putIfAbsent(row.slip, () => row.cases);
    }

    final lines = <int, PackingLine>{};
    for (final pos in posItems) {
      var dnQty = 0.0, packed = 0.0, draft = 0.0;
      var unclear = false, onNote = false;
      final cases = <int>{};
      final ofSlip = <String, _SlipShare>{};
      for (final row in rows) {
        if (!_countsOn(pos.idx, row, onlyComponents)) continue;
        onNote = true;
        final lineQty = _inLineUom(pos, row);
        if (lineQty == null) unclear = true;
        dnQty += lineQty ?? 0;
        // A slip's qty is in the Delivery Note row's UOM.
        final factor = row.qty == 0 ? 0.0 : (lineQty ?? 0) / row.qty;
        if (slips == null) {
          packed += (row.packedQty ?? 0) * factor;
        } else if (byNoteRow[row.name] case final own?) {
          packed += own.packed * factor;
          draft += own.draft * factor;
          cases.addAll(own.cases);
          for (final MapEntry(key: slip, value: share) in own.slips.entries) {
            (ofSlip[slip] ??= _SlipShare(share.draft, share.cases)).qty +=
                share.qty * factor;
          }
        }
      }
      dnQty = _round(dnQty);
      packed = _round(packed);
      draft = _round(draft);

      final ordered = _round(pos.quantity);
      final parts = _strapParts(pos, rows);
      final lacking = parts.straps == 0
          ? 0.0
          : math.max(0, parts.straps - parts.buckles) / parts.straps;
      final reached = math.max(0.0, dnQty - parts.inLineUom * lacking / 2);
      final checkBuckles =
          parts.straps != 0 && _round(parts.buckles - parts.straps) != 0;
      lines[pos.idx] = PackingLine(
        dnQty: dnQty,
        packed: packed,
        draft: draft,
        cases: _sorted(cases),
        slips: [
          for (final MapEntry(key: slip, value: share) in ofSlip.entries)
            PackingLineSlip(
              slip: slip,
              cases: share.cases,
              qty: _round(share.qty),
              draft: share.draft,
            ),
        ]..sort(_byCase),
        unclear: unclear,
        onNote: onNote,
        ordered: ordered,
        picked: unclear ? 0 : _round(math.min(ordered, reached)),
        whole: noteDocstatus == 0 || unclear
            ? math.max(ordered, dnQty)
            : dnQty,
        problem: unclear
            ? LineProblem.checkUom
            : dnQty == 0 && ordered != 0
            ? LineProblem.missing
            : dnQty < ordered
            ? LineProblem.short
            : dnQty > ordered
            ? LineProblem.over
            : checkBuckles
            ? LineProblem.checkBuckles
            : null,
        checkBuckles: checkBuckles,
        halfCounted: !unclear && dnQty > 0 && lacking > 0,
        status: unclear
            ? PackingStatus.notPacked
            : _round(packed + draft) > dnQty
            ? PackingStatus.over
            : _progress(packed, draft, dnQty),
      );
    }

    final slipsOfCase = <int, int>{};
    for (final cases in casesOfSlip.values) {
      for (final no in cases) {
        slipsOfCase.update(no, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final slipNames = casesOfSlip.keys.toList()
      ..sort((a, b) {
        final byCase = (casesOfSlip[a]!.firstOrNull ?? 0).compareTo(
          casesOfSlip[b]!.firstOrNull ?? 0,
        );
        return byCase != 0 ? byCase : a.compareTo(b);
      });

    double sum(double Function(PackingLine) value) =>
        _round(lines.values.fold(0, (total, line) => total + value(line)));
    final total = sum((line) => line.dnQty);
    final packed = sum((line) => line.packed);
    final draft = sum((line) => line.draft);
    final rowNames = {for (final row in noteItems) row.name};
    return PackingOverview._(
      lines: lines,
      byNoteRow: byNoteRow,
      packed: packed,
      draft: draft,
      total: total,
      slipsRead: slips != null,
      slipNames: slipNames,
      cases: _sorted(slipsOfCase.keys),
      sharedCases: _sorted([
        for (final entry in slipsOfCase.entries)
          if (entry.value > 1) entry.key,
      ]),
      unmatchedRows: countedRows
          .where(
            (row) => row.dnDetail == null || !rowNames.contains(row.dnDetail),
          )
          .length,
      ignoredDrafts: noteDocstatus == 0
          ? 0
          : {
              for (final row in slips ?? const <PackingSlipRow>[])
                if (row.docstatus == 0) row.slip,
            }.length,
      orphanRows: rows.where((row) => !lines.containsKey(_serial(row))).length,
      status: lines.values.any((line) => line.status == PackingStatus.over)
          ? PackingStatus.over
          : _progress(packed, draft, total),
      anyDraftSlip: countedRows.any((row) => row.docstatus == 0),
    );
  }

  /// The straps and buckles of a line, in pieces, and its straps in the line's
  /// stock UOM. Straps become belts with as many buckles.
  static ({double straps, double buckles, double inLineUom}) _strapParts(
    PosUploadItem pos,
    List<DeliveryNoteItem> rows,
  ) {
    var straps = 0.0, buckles = 0.0, inLineUom = 0.0;
    for (final row in rows) {
      if (_serial(row) != pos.idx) continue;
      if (row.itemGroup == 'Straps') {
        straps += _stockQty(row);
        inLineUom += _inLineUom(pos, row) ?? 0;
      } else if (row.itemGroup == 'Buckles') {
        buckles += _stockQty(row);
      }
    }
    return (
      straps: _round(straps),
      buckles: _round(buckles),
      inLineUom: inLineUom,
    );
  }

  /// In no slip at all, line by line as Desk counts it, so that a line over its
  /// DN Qty never hides one that is short.
  double get notStarted => _round(
    lines.values.fold(
      0,
      (sum, line) => sum + math.max(0, line.dnQty - line.packed - line.draft),
    ),
  );

  /// "3 Cases".
  String get casesCount =>
      '${cases.length} ${cases.length == 1 ? 'Case' : 'Cases'}';

  /// "Packed 480 of 1,560 · 120 in Draft Packing Slips · 3 Cases".
  String get summary {
    if (hasNoSlips) return 'No Packing Slips';
    return [
      'Packed ${formatQty(packed)} of ${formatQty(total)}',
      if (draft != 0) '${formatQty(draft)} in Draft Packing Slips',
      if (slipsRead) casesCount,
    ].join(' · ');
  }

  /// What the reader needs to know to trust the figures; empty when nothing.
  List<String> get notes => [
    if (!slipsRead) 'Submitted Packing Slips only.',
    if (sharedCases.isNotEmpty)
      'On more than one Packing Slip: case ${ranges(sharedCases)}.',
    if (unmatchedRows > 0)
      'Packing Slip rows that match no Delivery Note row: $unmatchedRows.',
    if (ignoredDrafts > 0)
      'Draft Packing Slips not counted, because the Delivery Note is '
          'submitted: $ignoredDrafts.',
    if (orphanRows > 0)
      'Delivery Note rows not in the POS Upload, not counted: $orphanRows.',
  ];

  static String formatQty(double value) =>
      FormattingHelper.formatQtyGrouped(value);

  /// [1, 2, 3, 7] as "1–3, 7". Expects ascending numbers.
  static String ranges(List<int> numbers) {
    final runs = <(int, int)>[];
    for (final no in numbers) {
      if (runs.isNotEmpty && no == runs.last.$2 + 1) {
        runs.last = (runs.last.$1, no);
      } else {
        runs.add((no, no));
      }
    }
    return runs
        .map((run) => run.$1 == run.$2 ? '${run.$1}' : '${run.$1}–${run.$2}')
        .join(', ');
  }

  static PackingStatus _progress(double packed, double draft, double target) =>
      packed != 0 && packed == target && draft == 0
      ? PackingStatus.packed
      : draft != 0
      ? PackingStatus.packing
      : packed != 0
      ? PackingStatus.partPacked
      : PackingStatus.notPacked;

  static bool _isComponent(DeliveryNoteItem row) =>
      isComponentGroup(row.itemGroup);

  static int _serial(DeliveryNoteItem row) =>
      int.tryParse(row.customInvoiceSerialNumber?.trim() ?? '') ?? 0;

  static double _round(double value) => (value * 1000).round() / 1000;

  static List<int> _sorted(Iterable<int> numbers) => numbers.toList()..sort();

  static int _byCase(PackingLineSlip a, PackingLineSlip b) {
    final byCase = (a.cases.firstOrNull ?? 0).compareTo(
      b.cases.firstOrNull ?? 0,
    );
    return byCase != 0 ? byCase : a.slip.compareTo(b.slip);
  }

  /// Pcs and Nos are the same unit.
  static String _uom(String? uom) {
    final key = (uom ?? '').trim().toLowerCase();
    return const {'pcs', 'pc', 'nos'}.contains(key) ? 'nos' : key;
  }

  static double _stockQty(DeliveryNoteItem row) {
    final stock = row.stockQty ?? 0;
    if (stock != 0) return stock;
    final factor = row.conversionFactor ?? 0;
    return row.qty * (factor == 0 ? 1 : factor);
  }

  /// The row's quantity in the POS line's stock UOM, or null when the row's
  /// UOMs match neither of the line's.
  static double? _inLineUom(PosUploadItem pos, DeliveryNoteItem row) {
    final target = _uom(pos.stockUom);
    final stockUom = _uom(row.stockUom);
    final uom = _uom(row.uom);
    // Unlike Desk, the app also meets sites whose POS lines have no UOM and
    // rows not saved yet: an unknown unit is taken as the same one.
    if (target.isEmpty || (stockUom.isEmpty && uom.isEmpty)) {
      return _stockQty(row);
    }
    final factor = pos.conversionFactor ?? 0;
    final posUom = _uom(pos.qtyUom);
    if (stockUom == target) return _stockQty(row);
    if (uom == target) return row.qty;
    if (factor != 0 && uom == posUom) return row.qty * factor;
    if (factor != 0 && stockUom == posUom) return _stockQty(row) * factor;
    return null;
  }
}

class _RowPacking {
  double packed = 0;
  double draft = 0;
  final Set<int> cases = {};

  /// By slip name, in the Delivery Note row's UOM.
  final Map<String, _SlipShare> slips = {};
}

class _SlipShare {
  _SlipShare(this.draft, this.cases);
  final bool draft;
  final List<int> cases;
  double qty = 0;
}
