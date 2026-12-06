enum PosDeliveryAction {
  outForDelivery('Out for Delivery'),
  deliveryReturn('Delivery Return'),
  delivered('Delivered'),
  pickUp('Pick up'),
  revertToPending('Revert to Pending'),
  complete('Complete'),

  /// Stock Manager correction: Out for Delivery → To Deliver, no alert.
  undoDispatch('Undo Dispatch'),

  /// Stock Manager correction: Delivered → Out for Delivery, no alert.
  undoDelivered('Undo Delivered'),

  /// Stock Manager correction: a picked-up Delivered → To Deliver, no alert.
  undoPickUp('Undo Pick up');

  const PosDeliveryAction(this.label);

  final String label;

  bool get requiresReason => this == deliveryReturn;

  /// Delivery actions record the outsourced driver. The Stock Manager-only
  /// actions (Revert to Pending, Complete and the three Undo corrections)
  /// only need a confirmation.
  bool get requiresDriver =>
      this == outForDelivery || this == deliveryReturn || this == delivered;

  /// Pick up: the customer collects at the counter, so instead of a driver it
  /// takes an optional free-text name of whoever collected the goods.
  bool get acceptsCollector => this == pickUp;

  /// Longest "Collected by" name the server accepts.
  static const collectorMaxLength = 140;

  /// Snackbar after a confirmed action is saved.
  String get successMessage => switch (this) {
    revertToPending => 'POS Upload reverted to Pending',
    complete => 'POS Upload marked Completed',
    pickUp => 'Pick up recorded',
    undoDispatch => 'Dispatch undone: back to To Deliver',
    undoDelivered => 'Delivery undone: back to Out for Delivery',
    undoPickUp => 'Pick up undone: back to To Deliver',
    _ => 'Delivery action recorded',
  };

  static PosDeliveryAction? fromLabel(Object? label) {
    for (final action in values) {
      if (action.label == label) return action;
    }
    return null;
  }
}

enum PosDeliveryReason {
  late('Late', 'Delivery delayed'),
  rejected('Rejected', 'Rejected by customer'),
  other('Other', 'Other reason');

  const PosDeliveryReason(this.label, this.description);

  final String label;
  final String description;

  static PosDeliveryReason? fromLabel(Object? label) {
    for (final reason in values) {
      if (reason.label == label) return reason;
    }
    return null;
  }
}

class PosDeliveryDriver {
  const PosDeliveryDriver({required this.name, required this.fullName});

  final String name;
  final String fullName;
}

class PosDeliveryDriverOptions {
  const PosDeliveryDriverOptions({
    required this.drivers,
    required this.defaultDriver,
  });

  final List<PosDeliveryDriver> drivers;
  final String? defaultDriver;
}

class PosDeliverySelection {
  const PosDeliverySelection({this.driver, this.reason, this.collectedBy});

  final String? driver;
  final PosDeliveryReason? reason;

  /// Pick up only: who collected the goods (optional, already trimmed).
  final String? collectedBy;
}
