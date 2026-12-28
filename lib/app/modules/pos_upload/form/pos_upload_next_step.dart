import 'package:multimax/app/data/models/order_progress.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';

/// Icons that say an action takes the order forward. An action with another
/// icon, or one the server does not describe, is still offered, but never as
/// the main one: the app cannot tell where it leads.
const _forwardIcons = {
  'forward',
  'local_shipping',
  'storefront',
  'done',
  'task_alt',
};

/// The main action: the first in the server's order that goes forward. Never
/// chosen by name, so an action this app has not seen works too.
WorkflowAction? primaryDeliveryAction(Iterable<WorkflowAction> actions) =>
    actions.where((action) => _forwardIcons.contains(action.icon)).firstOrNull;

/// What the Next step card says about [upload].
({String heading, String title, String? detail}) posUploadNextStep({
  required PosUpload upload,
  required OrderProgress? progress,
  required WorkflowAction? primary,
}) {
  final status = upload.status;
  final next = progress?.next ?? '';
  final preparing = status == 'Pending' || status == 'In Progress';
  // Without a next step or a warning something is still unknown: the card
  // says so instead of guessing.
  final unknown =
      preparing && progress != null && next.isEmpty && progress.warning.isEmpty;
  final details = [
    if (unknown)
      for (final stage in progress.stages) ...stage.details,
  ];
  final title = switch (status) {
    _ when details.contains('Loading…') => 'Loading…',
    _ when unknown => status,
    'Pending' when progress != null =>
      OrderProgress.usesStockEntry(upload.name)
          ? 'Prepare the Stock Entry'
          : 'Prepare the Delivery Note',
    'In Progress' when OrderProgress.usesStockEntry(upload.name) =>
      'Submit the Stock Entry',
    'In Progress' when next.isNotEmpty =>
      '${next[0].toUpperCase()}${next.substring(1)}',
    'To Deliver' when primary != null => 'Ready to deliver',
    'To Deliver' => 'Waiting for dispatch',
    'Out for Delivery' => 'On the way',
    _ => status,
  };
  final closed = status == 'Completed' || status == 'Cancelled';
  return (
    heading: closed ? 'Status' : 'Next step',
    title: title,
    detail:
        primary?.help ??
        details.where((text) => text.endsWith('could not be read')).firstOrNull,
  );
}
