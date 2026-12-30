import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/delivery_note_model.dart';
import 'package:multimax/app/data/models/packing_slip_model.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_cases_sheet.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_row.dart';

/// Names the open case, with the case before and after it. After the last one
/// comes a new case.
class PackingSlipCaseBar extends GetView<PackingSlipFormController> {
  const PackingSlipCaseBar({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final cases = controller.cases;
    final at = cases.indexWhere((it) => it.isOpen);
    final before = at > 0 ? cases[at - 1] : null;
    final after = at >= 0 && at < cases.length - 1 ? cases[at + 1] : null;
    final rows = controller.packingSlip.value!.items.length;
    final left = controller.leftOnNote;
    final canSwitch = controller.canSwitchCase;
    final target = controller.switchingTo.value;

    Widget arrow({
      required String tooltip,
      required IconData icon,
      required bool busy,
      required VoidCallback? onPressed,
    }) => IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon),
    );

    return Material(
      color: scheme.fg,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.border)),
        ),
        padding: sideInsets(
          context,
        ).add(const EdgeInsets.symmetric(vertical: AppSpace.s1)),
        child: Row(
          children: [
            arrow(
              tooltip: 'Previous case',
              icon: Icons.chevron_left,
              busy: before != null && target == before.slip,
              onPressed: canSwitch && before != null
                  ? () => controller.openCase(before)
                  : null,
            ),
            Expanded(
              child: Semantics(
                button: true,
                hint: 'Shows all cases',
                child: InkWell(
                  onTap: showPackingCases,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                controller.openCaseLabel,
                                style: text.titleMedium?.copyWith(
                                  color: scheme.text,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Icon(Icons.expand_more, color: scheme.textMuted),
                          ],
                        ),
                        Text(
                          [
                            '$rows row${rows == 1 ? '' : 's'}',
                            if (controller.linkedDeliveryNote.value != null)
                              left <= 0
                                  ? 'nothing left to pack'
                                  : '${packQty(left)} of '
                                        '${packQty(controller.noteQty)} left',
                          ].join(' · '),
                          textAlign: TextAlign.center,
                          style: text.bodySmall?.copyWith(
                            color: scheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (after != null)
              arrow(
                tooltip: 'Next case',
                icon: Icons.chevron_right,
                busy: target == after.slip,
                onPressed: canSwitch ? () => controller.openCase(after) : null,
              )
            else
              arrow(
                tooltip: 'New case',
                icon: Icons.add,
                busy: target == '',
                onPressed: controller.canStartNewCase
                    ? controller.newCase
                    : null,
              ),
          ],
        ),
      ),
    );
  });
}

/// The open case on top, what is still to pack below it.
class PackingSlipCaseAndRest extends StatefulWidget {
  const PackingSlipCaseAndRest({super.key});

  @override
  State<PackingSlipCaseAndRest> createState() => _PackingSlipCaseAndRestState();
}

class _PackingSlipCaseAndRestState extends State<PackingSlipCaseAndRest> {
  final controller = Get.find<PackingSlipFormController>();
  bool _showPacked = false;

  final _revealed = GlobalKey();
  String? _toReveal;
  late final Worker _packedWorker;

  @override
  void initState() {
    super.initState();
    _packedWorker = ever(controller.recentlyPackedDnDetail, (dnDetail) {
      // After a tap the user is in the list below and stays there.
      if (dnDetail.isEmpty || !controller.packedByScan) return;
      _toReveal = dnDetail;
      // The row comes with the frame after this one.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => WidgetsBinding.instance.addPostFrameCallback((_) => _reveal()),
      );
    });
  }

  @override
  void dispose() {
    _packedWorker.dispose();
    super.dispose();
  }

  void _reveal() {
    final row = _revealed.currentContext;
    if (!mounted || row == null) return;
    for (final edge in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      Scrollable.ensureVisible(row, alignmentPolicy: edge);
    }
  }

  Widget _cards(Map<String, List<DeliveryNoteItem>> bySerial) {
    final entries = bySerial.entries.toList();
    return SliverList.builder(
      itemCount: entries.length,
      itemBuilder: (_, index) => PackingSerialCard(
        key: ValueKey(entries[index].key),
        serial: entries[index].key,
        rows: entries[index].value,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final items = controller.packingSlip.value!.items;
    final note = controller.linkedDeliveryNote.value;
    // The last one packed first: it stays in sight however full the case is.
    final shown = controller.isDraft ? items.reversed.toList() : items;
    final toReveal = shown.firstWhereOrNull((it) => it.dnDetail == _toReveal);
    final rest = controller.rowsIn('Pending');
    final left = controller.leftOnNote;
    final packed = [
      for (final row in note?.items ?? const <DeliveryNoteItem>[])
        if (controller.leftOnRow(row) <= 0) row,
    ];

    return SliverMainAxisGroup(
      slivers: [
        if (items.isEmpty)
          SliverToBoxAdapter(
            child: _EmptyCase(
              label: controller.openCaseLabel,
              canPack: controller.isDraft && rest.isNotEmpty,
            ),
          )
        else
          // Built whole, so that a row anywhere in it can be scrolled to.
          SliverToBoxAdapter(
            child: Column(
              children: [
                for (final (index, item) in shown.indexed) ...[
                  if (index > 0) const Divider(height: 1),
                  _CaseRow(
                    item,
                    key: identical(item, toReveal) ? _revealed : null,
                  ),
                ],
              ],
            ),
          ),
        if (note != null)
          SliverToBoxAdapter(
            child: _Heading(
              title: rest.isEmpty ? 'Everything is in a case' : 'Still to pack',
              trailing: '${packQty(left)} of ${packQty(controller.noteQty)}',
              subtitle: note.name,
            ),
          ),
        _cards(rest),
        if (packed.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: ListTile(
              title: Text('Completed (${packed.length})'),
              trailing: Icon(
                _showPacked ? Icons.expand_less : Icons.expand_more,
              ),
              onTap: () => setState(() => _showPacked = !_showPacked),
            ),
          ),
          if (_showPacked) _cards(controller.rowsIn('Completed')),
        ],
      ],
    );
  });
}

class _Heading extends StatelessWidget {
  const _Heading({
    required this.title,
    required this.trailing,
    required this.subtitle,
  });

  final String title;
  final String trailing;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s4,
        AppSpace.s5,
        AppSpace.s4,
        AppSpace.s2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              title,
              style: text.titleMedium?.copyWith(
                color: scheme.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  trailing,
                  textAlign: TextAlign.end,
                  style: text.titleSmall?.copyWith(color: scheme.text),
                ),
                Text(
                  subtitle,
                  textAlign: TextAlign.end,
                  style: text.bodySmall?.copyWith(color: scheme.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCase extends StatelessWidget {
  const _EmptyCase({required this.label, required this.canPack});

  final String label;
  final bool canPack;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.all(AppSpace.s4),
      padding: const EdgeInsets.all(AppSpace.s6),
      decoration: BoxDecoration(
        color: scheme.subtle,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.borderStrong),
      ),
      child: Column(
        children: [
          Text(
            '$label is empty',
            textAlign: TextAlign.center,
            style: text.titleSmall?.copyWith(color: scheme.text),
          ),
          if (canPack)
            Text(
              'Scan the first item, or tap one below.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: scheme.textMuted),
            ),
        ],
      ),
    );
  }
}

/// What the open case holds of one item.
class _CaseRow extends GetView<PackingSlipFormController> {
  const _CaseRow(this.item, {super.key});

  final PackingSlipItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final small = text.bodySmall?.copyWith(color: scheme.textMuted);
    final about = serialAndName(item.customInvoiceSerialNumber, item.itemName);
    return Material(
      color: scheme.fg,
      child: PackingRowShell(
        dnDetail: item.dnDetail,
        item: item,
        onTap: () => controller.editItem(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s4,
            vertical: AppSpace.s3,
          ),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 56),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      packQty(item.qty),
                      style: text.titleLarge?.copyWith(
                        color: scheme.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item.uom.isNotEmpty) Text(item.uom, style: small),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.itemCode,
                      style: text.titleSmall?.copyWith(color: scheme.text),
                    ),
                    if (about.isNotEmpty) Text(about, style: small),
                    if (item.batchNo.isNotEmpty)
                      Text('Batch: ${item.batchNo}', style: small),
                  ],
                ),
              ),
              Obx(
                () => controller.isDraft
                    ? Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: scheme.textMuted,
                        semanticLabel: 'Change quantity',
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
