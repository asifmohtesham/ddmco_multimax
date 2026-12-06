/// Return reasons as the delivery history shows them. The workflow's own
/// inputs come from the server (see `workflow_action.dart`); this only gives
/// the timeline a friendlier description for the reasons recorded so far.
/// A reason not listed here is shown as recorded.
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
