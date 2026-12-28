import 'package:flutter/material.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:share_plus/share_plus.dart';

// Must match the column names in the controller's export builders
// (_buildPackingSlipExcel / buildDeliveryNoteExcelBytes).
List<String> _columnNames(ExportDocType docType, bool compact) {
  // Ref Code resolves from the POS Upload items by invoice serial.
  final base = compact
      ? [
          'Invoice Serial #',
          'Ref Code',
          'Item Name',
          'Qty',
          'Country of Origin',
        ]
      : [
          'Invoice Serial #',
          'Ref Code',
          'Variant Of',
          'Item Code',
          'Item Name',
          'Qty',
          'Country of Origin',
        ];
  return docType == ExportDocType.packingSlip ? ['Case #', ...base] : base;
}

const _shortLabels = {
  'Case #': 'Case',
  'Invoice Serial #': 'Serial',
  'Ref Code': 'Ref',
  'Variant Of': 'Variant',
  'Item Code': 'Code',
  'Item Name': 'Item',
  'Qty': 'Qty',
  'Country of Origin': 'Country',
};

/// Shares the Delivery Note or the Packing Slips as an Excel file.
void showPosUploadExportSheet(
  BuildContext context,
  PosUploadFormController controller,
) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      final hasDn = controller.deliveryNote.value != null;
      final hasPs = controller.packingSlips.isNotEmpty;
      // Default to the most-used export when available.
      var docType = hasPs
          ? ExportDocType.packingSlip
          : ExportDocType.deliveryNote;
      var compact = true;
      String? sortByColumn;
      var isExporting = false;
      return StatefulBuilder(
        builder: (ctx, setState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Export as Excel',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                SegmentedButton<ExportDocType>(
                  segments: [
                    ButtonSegment(
                      value: ExportDocType.deliveryNote,
                      icon: const Icon(Icons.local_shipping_outlined),
                      label: const Text('Delivery Note'),
                      enabled: hasDn,
                    ),
                    ButtonSegment(
                      value: ExportDocType.packingSlip,
                      icon: const Icon(Icons.inventory_outlined),
                      label: const Text('Packing Slip'),
                      enabled: hasPs,
                    ),
                  ],
                  selected: {docType},
                  onSelectionChanged: isExporting
                      ? null
                      : (selection) => setState(() {
                          docType = selection.first;
                          // Reset sort only if the column doesn't exist
                          // for the new doc type (Case # is PS-only).
                          if (sortByColumn != null &&
                              !_columnNames(
                                docType,
                                compact,
                              ).contains(sortByColumn)) {
                            sortByColumn = null;
                          }
                        }),
                ),
                if (!hasPs || !hasDn) ...[
                  const SizedBox(height: 6),
                  Text(
                    !hasPs
                        ? 'No packing slips yet'
                        : 'Delivery note not available',
                    style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('Compact'),
                  subtitle: Text(
                    _columnNames(
                      docType,
                      compact,
                    ).map((c) => _shortLabels[c]!).join(' · '),
                  ),
                  value: compact,
                  onChanged: isExporting
                      ? null
                      : (v) => setState(() {
                          compact = v;
                          sortByColumn = null;
                        }),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  // ignore: deprecated_member_use
                  value: sortByColumn,
                  decoration: const InputDecoration(
                    labelText: 'Sort by',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('None (natural order)'),
                    ),
                    ..._columnNames(docType, compact).map(
                      (name) =>
                          DropdownMenuItem(value: name, child: Text(name)),
                    ),
                  ],
                  onChanged: isExporting
                      ? null
                      : (v) => setState(() => sortByColumn = v),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: isExporting
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Theme.of(ctx).colorScheme.onPrimary,
                          ),
                        )
                      : const Icon(Icons.table_view_outlined),
                  label: Text(isExporting ? 'Exporting…' : 'Share as Excel'),
                  onPressed: isExporting
                      ? () {}
                      : () async {
                          setState(() => isExporting = true);
                          final docLabel = docType == ExportDocType.packingSlip
                              ? 'Packing Slip'
                              : 'Delivery Note';
                          try {
                            final filePath =
                                docType == ExportDocType.packingSlip
                                ? await controller.buildPackingSlipExcel(
                                    compact: compact,
                                    sortByColumn: sortByColumn,
                                  )
                                : await controller.buildDeliveryNoteExcel(
                                    compact: compact,
                                    sortByColumn: sortByColumn,
                                  );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            await Share.shareXFiles(
                              [
                                XFile(
                                  filePath,
                                  mimeType:
                                      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                                ),
                              ],
                              subject:
                                  '${controller.posUpload.value?.name} – $docLabel',
                            );
                          } catch (e) {
                            if (ctx.mounted) {
                              setState(() => isExporting = false);
                            }
                            // GlobalSnackbar uses Get's global overlay, not
                            // ctx — safe even after the sheet was popped
                            // (e.g. Share.shareXFiles throws post-pop).
                            GlobalSnackbar.error(message: 'Export failed: $e');
                          }
                        },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
