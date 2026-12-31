import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_fields.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/ps_serial_balance.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_nested.dart';

String packQty(double qty) => FormattingHelper.formatQty(qty);

/// Status ink for text and icons: x700 in light mode, x300 in dark.
Color statusInk(
  BuildContext context, {
  required Color light,
  required Color dark,
}) => Theme.of(context).brightness == Brightness.dark ? dark : light;

Color doneInk(BuildContext context) =>
    statusInk(context, light: AppColors.green700, dark: AppColors.green300);

Color warnInk(BuildContext context) =>
    statusInk(context, light: AppColors.orange700, dark: AppColors.orange300);

extension PackRow on PackingSlipFormController {
  bool get isDraft => packingSlip.value?.docstatus == 0;

  /// Packs [row] into the open case: changes what the case already holds of
  /// it, else adds it.
  void packRow(DeliveryNoteItem row) {
    if (!isDraft) return;
    final own = getCurrentSlipItem(row.name);
    own == null ? prepareSheetForAdd(row) : editItem(own);
  }
}

/// What every row or tile of the form does alike: a tap opens the quantity,
/// a swipe removes [item] from the case, a spinner covers it while the item
/// sheet is prepared, and it is tinted right after a scan packed it.
class PackingRowShell extends GetView<PackingSlipFormController> {
  const PackingRowShell({
    super.key,
    required this.dnDetail,
    required this.onTap,
    required this.child,
    this.item,
    this.radius = 0,
  });

  final String? dnDetail;
  final VoidCallback onTap;
  final Widget child;

  /// What the open case holds of this row.
  final PackingSlipItem? item;
  final double radius;

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = Theme.of(context).colorScheme;
    final item = this.item;
    final canEdit = controller.isDraft;
    final waiting =
        (dnDetail != null && controller.waitingForDnDetail.value == dnDetail) ||
        (item != null &&
            controller.isLoadingItemEdit.value &&
            controller.loadingForItemName.value == item.name);
    final justPacked =
        dnDetail != null && controller.recentlyPackedDnDetail.value == dnDetail;

    Widget row = AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      color: justPacked
          ? colors.tertiaryContainer.withValues(alpha: 0.35)
          : colors.tertiaryContainer.withValues(alpha: 0),
      child: Stack(
        children: [
          child,
          if (waiting)
            Positioned.fill(
              child: ColoredBox(
                color: colors.surface.withValues(alpha: 0.65),
                child: const Center(
                  child: SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    row = InkWell(
      borderRadius: BorderRadius.circular(radius),
      onTap: canEdit && !waiting ? onTap : null,
      child: row,
    );
    if (item == null || !canEdit) return row;
    return Dismissible(
      key: ValueKey(item.name),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        controller.deleteItem(item);
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpace.s5),
        color: AppColors.red700,
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 28),
      ),
      child: row,
    );
  });
}

/// A small tag: 'Case 2 · 24'.
class PackingTag extends StatelessWidget {
  const PackingTag(this.label, {super.key, this.strong = false});

  final String label;

  /// The open case.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2, vertical: 2),
      decoration: BoxDecoration(
        color: strong ? scheme.primary : scheme.subtle,
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(
          color: strong ? scheme.primary : scheme.borderStrong,
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: strong ? scheme.onPrimary : scheme.text,
        ),
      ),
    );
  }
}

/// A Delivery Note row: what is left of it, and which cases hold the rest.
class PackingNoteRow extends GetView<PackingSlipFormController> {
  const PackingNoteRow({super.key, required this.row, required this.values});

  final DeliveryNoteItem row;
  final PackingValues values;

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final outline = controller.rowOutline;
    final labelled = outline.find('item_code')!.label;
    final left = controller.leftOnRow(row);
    final packed = controller.getPackedQtyForDnItem(row.name);
    final bySlip = controller.packedBySlip(row.name);
    final idx = row.idx ?? 0;
    final below = isLargeText(context);

    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PackingLines(outline: outline, values: values),
        // A bare number would say nothing.
        if (idx > 0)
          labelled
              ? PackingField('Row #', '$idx', labelled: true)
              : Text(
                  'Row #$idx',
                  style: text.bodySmall?.copyWith(color: scheme.textMuted),
                ),
      ],
    );
    final figures = [
      if (left <= 0)
        Icon(
          Icons.check_circle,
          color: doneInk(context),
          semanticLabel: 'All packed',
        )
      else
        Text(
          '${packQty(left)} left',
          style: text.titleMedium?.copyWith(
            color: scheme.text,
            fontWeight: FontWeight.w700,
          ),
        ),
      PackingFigure(
        field: outline.find('qty')!,
        values: {...values, 'qty': '${packQty(packed)} / ${packQty(row.qty)}'},
        label: 'PS Qty / DN Qty',
        small: true,
        inline: below,
      ),
    ];

    return PackingRowShell(
      dnDetail: row.name,
      item: controller.getCurrentSlipItem(row.name),
      onTap: () => controller.packRow(row),
      child: PackingNested(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (below) ...[
              fields,
              Wrap(
                spacing: AppSpace.s4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: figures,
              ),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: fields),
                  const SizedBox(width: AppSpace.s3),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: figures,
                  ),
                ],
              ),
            if (bySlip.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s1),
                child: Wrap(
                  spacing: AppSpace.s1,
                  runSpacing: AppSpace.s1,
                  children: [
                    for (final it in controller.cases)
                      if (bySlip[it.slip] case final qty?)
                        PackingTag(
                          '${it.label} · '
                          '${outline.find('qty')!.label ? 'Qty ' : ''}'
                          '${packQty(qty)}',
                          strong: it.isOpen,
                        ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  });
}

/// Delivery Note rows of one invoice serial under its name and quantities,
/// as wide as the screen, like the rows of the open case.
class PackingSerialSection extends GetView<PackingSlipFormController> {
  const PackingSerialSection({
    super.key,
    required this.serial,
    required this.rows,
  });

  final String serial;

  /// The rows to show; the quantities are those of the whole serial.
  final List<DeliveryNoteItem> rows;

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    // What is left first, each part in the order of the note.
    final sorted = [
      ...rows.where((row) => controller.leftOnRow(row) > 0),
      ...rows.where((row) => controller.leftOnRow(row) <= 0),
    ];
    final name = controller.nameOfSerial(serial);
    final posQty = controller.getPosUploadQtyForSerial(serial);
    final warning = strapBuckleWarning(
      controller.linkedDeliveryNote.value?.items ?? const [],
      serial,
    );
    final outline = controller.rowOutline;
    final named = outline.shows('pos_name');
    // Variant Of and Item Group are on what the case holds, not here.
    final values = {
      for (final row in sorted)
        row: <String, String>{
          'serial': serial,
          'pos_name': name,
          'item_code': row.itemCode,
          'item_name': named && sameItemName(row.itemName, name)
              ? ''
              : row.itemName ?? '',
          'batch_no': row.batchNo ?? '',
          'uom': row.uom ?? '',
        },
    };
    final edge = BorderSide(color: scheme.border);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s2),
      child: Material(
        color: scheme.fg,
        shape: Border(top: edge, bottom: edge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: scheme.subtle,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s4,
                vertical: AppSpace.s2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PackingSerialHeading(
                    outline: outline,
                    values: joinPackingValues(values.values),
                  ),
                  Text(
                    [
                      if (posQty != null) 'POS Qty ${packQty(posQty)}',
                      'DN Qty '
                          '${packQty(controller.getTotalDnQtyForSerial(serial))}',
                      'PS Qty ${packQty(controller.getGlobalPackedQty(serial))} '
                          '${controller.getUomForSerial(serial)}',
                    ].join(' · '),
                    style: text.bodySmall?.copyWith(color: scheme.textMuted),
                  ),
                  if (warning != null)
                    Text(
                      warning,
                      style: text.bodySmall?.copyWith(
                        color: warnInk(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            for (final (index, row) in sorted.indexed) ...[
              if (index > 0) const Divider(height: 1),
              PackingNoteRow(
                key: ValueKey(row.name),
                row: row,
                values: values[row]!,
              ),
            ],
          ],
        ),
      ),
    );
  });
}
