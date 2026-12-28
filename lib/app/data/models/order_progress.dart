import 'dart:convert';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/core/utils/html_text.dart';

/// Whole percent: 100 only when complete, and never 0 once something is there.
int stagePercent(double part, double whole) {
  if (whole <= 0 || part <= 0) return 0;
  if (part >= whole) return 100;
  return (part / whole * 100).round().clamp(1, 99);
}

enum StageColour { grey, red, blue, orange, green }

/// A part of a stage's bar, in percent of it.
typedef StageFill = ({StageColour colour, int percent});

/// One stage of a POS Upload.
class OrderStage {
  const OrderStage(
    this.name, {
    this.reached = false,
    this.current = false,
    this.skipped = false,
    this.fills = const [],
    this.state = '',
    this.colour = StageColour.grey,
    this.details = const [],
  });

  final String name;
  final bool reached;
  final bool current;

  /// Passed over, such as Out for Delivery when the customer picks up.
  final bool skipped;
  final List<StageFill> fills;

  /// "In Progress · 66%", in [colour]; empty when there is nothing to say.
  final String state;
  final StageColour colour;
  final List<String> details;

  /// Passed: behind the order, with nothing left in draft.
  bool get done => reached && !current && colour != StageColour.red;

  bool get hasSomethingToSay => reached || current || details.isNotEmpty;
}

/// The document that delivers an order; null when there is none yet.
sealed class OrderNote {
  const OrderNote();
}

class OrderNoteLoading extends OrderNote {
  const OrderNoteLoading();
}

class OrderNoteUnread extends OrderNote {
  const OrderNoteUnread();
}

/// More than one submitted Delivery Note.
class OrderNoteSeveral extends OrderNote {
  const OrderNoteSeveral();
}

class OrderDeliveryNote extends OrderNote {
  const OrderDeliveryNote({this.name, required this.docstatus});

  /// Null while the note is not saved.
  final String? name;
  final int docstatus;
}

/// When an order entered each status, and whether it was picked up. Only the
/// history says so: `versions` holds the last ten changes.
class OrderHistory {
  const OrderHistory({this.times = const {}, this.pickedUp});

  final Map<String, String> times;

  /// Null when the history does not reach that far.
  final bool? pickedUp;

  static final _summary = RegExp(
    r'^POS delivery · (Pick up|Delivered)(?= ·|$)',
  );

  /// Reads `frappe.desk.form.load.get_docinfo`.
  factory OrderHistory.fromDocinfo(Map<String, dynamic>? docinfo) {
    final times = <String, String>{};
    bool? pickedUp;
    for (final version in _newestFirst(docinfo?['versions'])) {
      final data = _decode(version['data']);
      final changed = data?['changed'];
      if (changed is! List) continue;
      final change = changed
          .whereType<List>()
          .where((own) => own.length >= 3 && own[0] == 'status')
          .firstOrNull;
      if (change == null) continue;
      final status = '${change[2]}';
      if (times.containsKey(status)) continue;
      times[status] = '${version['creation'] ?? ''}';
      if (status == 'Delivered') {
        final reference = data?['updater_reference'];
        final audit = reference is Map ? reference['pos_delivery'] : null;
        pickedUp =
            (audit is Map && audit['action'] == 'Pick up') ||
            change[1] == 'To Deliver';
      }
    }
    if (pickedUp == null) {
      for (final log in _newestFirst(docinfo?['workflow_logs'])) {
        final text = htmlToPlainText('${log['content'] ?? ''}');
        final action = _summary.firstMatch(text)?.group(1);
        if (action == null) continue;
        pickedUp = action == 'Pick up';
        break;
      }
    }
    return OrderHistory(times: times, pickedUp: pickedUp);
  }

  static List<Map> _newestFirst(Object? rows) =>
      (rows is List ? rows.whereType<Map>().toList() : <Map>[])
        ..sort((a, b) => '${b['creation']}'.compareTo('${a['creation']}'));

  static Map? _decode(Object? data) {
    if (data is String) {
      try {
        data = jsonDecode(data);
      } on FormatException {
        return null;
      }
    }
    return data is Map ? data : null;
  }
}

/// How far a POS Upload is, as stages.
///
/// The Dart twin of `pos_order_stages`, `pos_stage_history` and
/// `pos_stage_percent` in the Desk Client Scripts (`erp-scripts`,
/// `Delivery Note-Variant Of.js`). Change them together.
class OrderProgress {
  const OrderProgress._({
    required this.stages,
    required this.cancelled,
    required this.warning,
    required this.next,
  });

  final List<OrderStage> stages;
  final bool cancelled;

  /// Where the order and its Delivery Note contradict each other, or empty.
  final String warning;

  /// What has to happen next, or empty.
  final String next;

  /// The number of the last current stage; 0 when the status is none of them.
  int get step => stages.lastIndexWhere((stage) => stage.current) + 1;

  static const _statuses = [
    'Pending',
    'In Progress',
    'To Deliver',
    'Out for Delivery',
    'Delivered',
    'Completed',
  ];

  /// Whether [name] is delivered by a Stock Entry (MX-, KX-).
  static bool usesStockEntry(String name) => _hasPrefix(name, {'MX', 'KX'});

  /// Whether [name] is delivered by a Delivery Note (ML-, KA-).
  static bool usesDeliveryNote(String name) => _hasPrefix(name, {'ML', 'KA'});

  static bool _hasPrefix(String name, Set<String> prefixes) =>
      name.length >= 2 && prefixes.contains(name.substring(0, 2).toUpperCase());

  /// Whether the history can say anything about an order in [status].
  static bool needsHistory(String status) => _statuses.indexOf(status) >= 2;

  /// An order that a Stock Entry delivers. [docstatus] is null when it has
  /// none; when the entry could not be [read], the order's status says as much.
  factory OrderProgress.stockEntry({
    required PosUpload order,
    required int? docstatus,
    bool read = true,
    bool loading = false,
    OrderHistory? history,
  }) {
    final at = _statuses.indexOf(order.status);
    final entry = read
        ? docstatus
        : switch (order.status) {
            'In Progress' => 0,
            'Completed' => 1,
            _ => null,
          };
    return _finish(order.status, [
      _pending(order, at),
      if (loading)
        const OrderStage('Stock Entry', details: ['Loading…'])
      else
        switch (entry) {
          1 => const OrderStage(
            'Stock Entry',
            reached: true,
            state: 'Submitted',
            colour: StageColour.blue,
            fills: [(colour: StageColour.blue, percent: 100)],
          ),
          0 => OrderStage(
            'Stock Entry',
            reached: true,
            current: at == 1,
            state: 'In Progress',
            colour: StageColour.red,
            fills: const [(colour: StageColour.red, percent: 100)],
            details: const ['Draft'],
          ),
          _ => const OrderStage('Stock Entry'),
        },
      _later('Completed', at, history),
    ], settled: !loading);
  }

  /// An order that a Delivery Note delivers. [overview] holds the quantities
  /// and is needed with an [OrderDeliveryNote]; [packingLoading] says that its
  /// slips are not there yet, and [historyLoading] the same of [history].
  factory OrderProgress.deliveryNote({
    required PosUpload order,
    required OrderNote? note,
    PackingOverview? overview,
    bool packingLoading = false,
    OrderHistory? history,
    bool historyLoading = false,
  }) {
    final status = order.status;
    final at = _statuses.indexOf(status);
    const qty = PackingOverview.formatQty;
    String of(double part, double whole) => '${qty(part)} of ${qty(whole)}';

    final stages = [_pending(order, at)];
    var warning = '';
    var next = '';
    // Only a note has slips to wait for.
    packingLoading = packingLoading && note is OrderDeliveryNote;
    final settled =
        note is! OrderNoteLoading &&
        note is! OrderNoteUnread &&
        !packingLoading;

    // ── Delivery Note ──
    final own = note is OrderDeliveryNote && overview != null ? overview : null;
    final submitted = note is OrderDeliveryNote && note.docstatus == 1;
    final draftNote = note is OrderDeliveryNote && note.docstatus == 0;
    final picked = own == null ? 0 : stagePercent(own.picked, own.ordered);
    final pickedOf = own == null ? '' : of(own.picked, own.ordered);
    stages.add(switch (note) {
      OrderNoteLoading() => const OrderStage(
        'Delivery Note',
        details: ['Loading…'],
      ),
      OrderNoteUnread() => OrderStage(
        'Delivery Note',
        current: at == 1,
        details: const ['Could not be read'],
      ),
      OrderNoteSeveral() => OrderStage(
        'Delivery Note',
        reached: true,
        current: at == 1,
        state: 'Several Delivery Notes',
        colour: StageColour.red,
      ),
      null when at == 1 => const OrderStage(
        'Delivery Note',
        current: true,
        state: 'In Progress · 0%',
        colour: StageColour.red,
        details: ['No Delivery Note'],
      ),
      null => const OrderStage('Delivery Note'),
      _ when submitted => OrderStage(
        'Delivery Note',
        reached: true,
        current: at == 1,
        state: 'Submitted',
        colour: StageColour.blue,
        fills: const [(colour: StageColour.blue, percent: 100)],
        details: [if (pickedOf.isNotEmpty) pickedOf],
      ),
      _ => OrderStage(
        'Delivery Note',
        reached: true,
        current: at == 1,
        state: '${at == 1 ? 'In Progress' : 'Draft'} · $picked%',
        colour: StageColour.red,
        fills: [(colour: StageColour.red, percent: picked)],
        details: [if (pickedOf.isNotEmpty) pickedOf],
      ),
    });

    // ── Packing ──
    var packingLeft = 'finish packing';
    if (own == null) {
      stages.add(const OrderStage('Packing'));
    } else if (packingLoading) {
      stages.add(const OrderStage('Packing', details: ['Loading…']));
    } else if (own.hasNoSlips) {
      stages.add(const OrderStage('Packing', details: ['No Packing Slips']));
    } else {
      final packed = own.packedOfWhole;
      final draft = own.draftOfWhole;
      final whole = own.whole;
      final onSlips = ((packed + draft) * 1000).round() / 1000;
      final blue = stagePercent(packed, whole);
      final both = stagePercent(onSlips, whole);
      final anyDraft = own.anyDraftSlip;
      if (onSlips > 0 && onSlips >= whole) {
        packingLeft = anyDraft ? 'submit the Packing Slips' : '';
      }
      final cases = own.cases.length;
      stages.add(
        !own.slipsRead && packed == 0
            ? const OrderStage(
                'Packing',
                details: ['Packing Slips could not be read'],
              )
            : OrderStage(
                'Packing',
                reached: true,
                current: at == 1 && draftNote,
                state: '${anyDraft ? 'Draft' : 'Submitted'} · $both%',
                colour: anyDraft ? StageColour.red : StageColour.blue,
                fills: [
                  if (blue > 0) (colour: StageColour.blue, percent: blue),
                  if (anyDraft)
                    (
                      colour: StageColour.red,
                      percent: math.max(1, both - blue),
                    ),
                ],
                details: [
                  of(onSlips, whole),
                  if (packed > 0 && draft > 0)
                    '${qty(packed)} submitted · $blue%',
                  if (cases > 0) '$cases ${cases == 1 ? 'case' : 'cases'}',
                ],
              ),
      );
    }

    // ── Delivery ──
    final reason = order.returnReason;
    stages.add(
      at == 2 && reason != null
          ? OrderStage(
              'To Deliver',
              reached: true,
              current: true,
              state: 'Returned: $reason',
              colour: StageColour.orange,
              fills: const [(colour: StageColour.blue, percent: 100)],
              details: _time(history?.times['To Deliver']),
            )
          : _later('To Deliver', at, history),
    );
    final pickedUp = history?.pickedUp;
    stages.add(
      at > 3 && pickedUp != false
          ? OrderStage(
              'Out for Delivery',
              skipped: pickedUp == true,
              details: [
                pickedUp == true
                    ? 'Picked up'
                    : historyLoading
                    ? 'Loading…'
                    : 'Not recorded',
              ],
            )
          : _later('Out for Delivery', at, history),
    );
    stages
      ..add(_later('Delivered', at, history))
      ..add(_later('Completed', at, history));

    // ── What to do, and what does not add up ──
    if (settled || own != null) {
      if (at >= 2 && !submitted && note is! OrderNoteSeveral) {
        final name = note is OrderDeliveryNote ? note.name : null;
        warning = draftNote
            ? 'This order is $status, but '
                  '${name == null ? 'the Delivery Note' : 'Delivery Note $name'}'
                  ' is still a draft.'
            : 'This order is $status, but it has no submitted Delivery Note.';
      } else if (at == 1 && submitted) {
        warning =
            'The Delivery Note is submitted, but this order is still In '
            'Progress. A Stock Manager should check it.';
      }
    }
    if (settled && at == 1) {
      if (note == null) {
        next = 'create the Delivery Note';
      } else if (draftNote && own != null) {
        next = own.picked < own.ordered
            ? 'finish the Delivery Note'
            : own.toCheck
            ? 'check the lines'
            : packingLeft.isEmpty
            ? 'submit the Delivery Note'
            : packingLeft;
      }
    }
    return _finish(
      status,
      stages,
      warning: warning,
      next: next,
      settled: settled,
    );
  }

  static OrderProgress _finish(
    String status,
    List<OrderStage> stages, {
    String warning = '',
    String next = '',
    required bool settled,
  }) {
    final cancelled = status == 'Cancelled';
    if (cancelled) {
      warning = 'This order is Cancelled.';
      stages = [
        for (final stage in stages)
          OrderStage(
            stage.name,
            reached: stage.reached,
            skipped: stage.skipped,
            state: stage.state,
            details: stage.details,
            fills: [
              for (final fill in stage.fills)
                (colour: StageColour.grey, percent: fill.percent),
            ],
          ),
      ];
    }
    final last = stages.lastIndexWhere((stage) => stage.current);
    if (settled && next.isEmpty && warning.isEmpty && last >= 0) {
      next =
          stages
              .skip(last + 1)
              .where((stage) => !stage.skipped)
              .firstOrNull
              ?.name ??
          '';
    }
    return OrderProgress._(
      stages: stages,
      cancelled: cancelled,
      warning: warning,
      next: next,
    );
  }

  static OrderStage _pending(PosUpload order, int at) => OrderStage(
    'Pending',
    reached: true,
    current: at == 0,
    fills: const [(colour: StageColour.grey, percent: 100)],
    details: _time(order.creation),
  );

  /// A stage that has only a status and a time.
  static OrderStage _later(String name, int at, OrderHistory? history) {
    final index = _statuses.indexOf(name);
    if (at < index) return OrderStage(name);
    final colour = name == 'Completed' ? StageColour.green : StageColour.blue;
    return OrderStage(
      name,
      reached: true,
      current: at == index,
      colour: colour,
      fills: [(colour: colour, percent: 100)],
      details: _time(history?.times[name]),
    );
  }

  static List<String> _time(String? value) {
    final time = DateTime.tryParse(value ?? '');
    return time == null ? const [] : [DateFormat('d MMM HH:mm').format(time)];
  }
}
