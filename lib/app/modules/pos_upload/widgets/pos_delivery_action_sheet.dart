import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_delivery.dart';

Future<PosDeliverySelection?> showPosDeliveryActionSheet(
  BuildContext context,
  PosDeliveryAction action,
  PosDeliveryDriverOptions options,
) {
  return showModalBottomSheet<PosDeliverySelection>(
    context: context,
    backgroundColor: context.scheme.fg,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _PosDeliveryActionSheet(action: action, options: options),
  );
}

/// Confirms a Stock Manager action that takes no driver (Revert to Pending,
/// Complete, Undo Dispatch, Undo Delivered). [status] is the POS Upload's
/// current status. Resolves `true` only on Confirm; dismissing sends nothing.
Future<bool?> showPosConfirmActionSheet(
  BuildContext context,
  PosDeliveryAction action, {
  String? status,
}) {
  const noAlert = 'No alert is sent.';
  final explanation = switch (action) {
    PosDeliveryAction.complete =>
      'The delivered POS Upload is closed as Completed. Its Delivery Note must '
          'still be submitted. No further delivery actions are possible.',
    PosDeliveryAction.undoDispatch =>
      'Use this when the POS Upload was marked Out for Delivery by mistake. It '
          'goes back to To Deliver with the same Delivery Note. $noAlert',
    PosDeliveryAction.undoDelivered =>
      'Use this when the POS Upload was marked Delivered by mistake. It goes '
          'back to Out for Delivery with the same dispatch and Delivery Note. '
          '$noAlert',
    PosDeliveryAction.revertToPending
        when status == 'Out for Delivery' || status == 'Delivered' =>
      'The POS Upload goes back to Pending so it can be edited or '
          're-imported. Its Delivery Note stays submitted: cancel or amend it '
          'to move the POS Upload on again. $noAlert',
    _ =>
      'The POS Upload goes back to Pending so it can be edited or '
          're-imported. Saving its Delivery Note or Stock Entry moves it '
          'to In Progress again.',
  };
  return showModalBottomSheet<bool>(
    context: context,
    backgroundColor: context.scheme.fg,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final scheme = sheetContext.scheme;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                action.label,
                style: theme.textTheme.titleLarge?.copyWith(color: scheme.text),
              ),
              const SizedBox(height: 16),
              Text(
                explanation,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.textMuted,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (ModalRoute.isCurrentOf(sheetContext) == true) {
                    Navigator.of(sheetContext).pop(true);
                  }
                },
                child: const Text('Confirm'),
              ),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).maybePop(),
                style: TextButton.styleFrom(foregroundColor: scheme.textMuted),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Records a Pick up: the customer collects at the counter, so there is no
/// driver, only an optional "Collected by" name. Resolves to a selection on
/// Confirm (with `collectedBy` null when left blank); dismissing sends nothing.
Future<PosDeliverySelection?> showPosPickUpSheet(BuildContext context) {
  return showModalBottomSheet<PosDeliverySelection>(
    context: context,
    backgroundColor: context.scheme.fg,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _PosPickUpSheet(),
  );
}

class _PosPickUpSheet extends StatefulWidget {
  const _PosPickUpSheet();

  @override
  State<_PosPickUpSheet> createState() => _PosPickUpSheetState();
}

class _PosPickUpSheetState extends State<_PosPickUpSheet> {
  final _collectedBy = TextEditingController();

  @override
  void dispose() {
    _collectedBy.dispose();
    super.dispose();
  }

  void _confirm() {
    if (ModalRoute.isCurrentOf(context) != true) return;
    final name = _collectedBy.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    Navigator.of(
      context,
    ).pop(PosDeliverySelection(collectedBy: name.isEmpty ? null : name));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = context.scheme;
    // Keep the field above the keyboard.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + keyboard),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              PosDeliveryAction.pickUp.label,
              style: theme.textTheme.titleLarge?.copyWith(color: scheme.text),
            ),
            const SizedBox(height: 16),
            Text(
              'The customer collected the goods, so no driver is recorded. '
              'The POS Upload moves to Delivered.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('pos-pick-up-collected-by'),
              controller: _collectedBy,
              maxLength: PosDeliveryAction.collectorMaxLength,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _confirm(),
              style: theme.textTheme.bodyLarge?.copyWith(color: scheme.text),
              decoration: InputDecoration(
                labelText: 'Collected by (optional)',
                labelStyle: TextStyle(color: scheme.textMuted),
                border: const OutlineInputBorder(),
                filled: true,
                fillColor: scheme.subtle,
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _confirm, child: const Text('Confirm')),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              style: TextButton.styleFrom(foregroundColor: scheme.textMuted),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PosDeliveryActionSheet extends StatefulWidget {
  final PosDeliveryAction action;
  final PosDeliveryDriverOptions options;

  const _PosDeliveryActionSheet({required this.action, required this.options});

  @override
  State<_PosDeliveryActionSheet> createState() =>
      _PosDeliveryActionSheetState();
}

class _PosDeliveryActionSheetState extends State<_PosDeliveryActionSheet> {
  String? _driver;
  PosDeliveryReason? _reason;

  @override
  void initState() {
    super.initState();
    final defaultDriver = widget.options.defaultDriver;
    if (widget.options.drivers.any((driver) => driver.name == defaultDriver)) {
      _driver = defaultDriver;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = context.scheme;
    final drivers = widget.options.drivers;
    final fieldText = theme.textTheme.bodyLarge?.copyWith(color: scheme.text);

    InputDecoration fieldDecoration(String label) => InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: scheme.textMuted),
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: scheme.subtle,
    );

    final driver = _driver;
    final canSubmit =
        driver != null && (!widget.action.requiresReason || _reason != null);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.action.label,
              style: theme.textTheme.titleLarge?.copyWith(color: scheme.text),
            ),
            const SizedBox(height: 16),
            if (drivers.isEmpty)
              Text(
                'No active drivers available',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.textMuted,
                ),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: driver,
                isExpanded: true,
                dropdownColor: scheme.fg,
                style: fieldText,
                decoration: fieldDecoration('Driver'),
                items: [
                  for (final option in drivers)
                    DropdownMenuItem(
                      value: option.name,
                      child: Text(
                        option.fullName,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _driver = value),
              ),
            if (widget.action.requiresReason && drivers.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<PosDeliveryReason>(
                isExpanded: true,
                dropdownColor: scheme.fg,
                style: fieldText,
                decoration: fieldDecoration('Return Reason'),
                items: [
                  for (final reason in PosDeliveryReason.values)
                    DropdownMenuItem(value: reason, child: Text(reason.label)),
                ],
                onChanged: (value) => setState(() => _reason = value),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: canSubmit
                  ? () {
                      if (ModalRoute.isCurrentOf(context) == true) {
                        Navigator.of(context).pop(
                          PosDeliverySelection(driver: driver, reason: _reason),
                        );
                      }
                    }
                  : null,
              child: const Text('Confirm'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              style: TextButton.styleFrom(foregroundColor: scheme.textMuted),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
