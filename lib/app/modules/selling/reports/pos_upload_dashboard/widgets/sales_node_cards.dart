import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_logic.dart';

/// "1 customer", "1,316 customers".
String countLabel(int n, String noun) =>
    '${FormattingHelper.formatQtyGrouped(n.toDouble())} $noun${n == 1 ? '' : 's'}';

String _money(SalesNode node, double amount) =>
    '${node.currency} ${FormattingHelper.formatAmount(amount)}'.trim();

/// An Account Manager's place, amount, share and top items. Tapping opens
/// the customers, which the screen lists below the card.
class ManagerSalesCard extends StatelessWidget {
  const ManagerSalesCard({
    super.key,
    required this.manager,
    required this.fields,
    required this.isExpanded,
    required this.onToggle,
  });

  final SalesNode manager;
  final FieldsState fields;
  final bool isExpanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    final counts = [
      if (fields.shows('upload_count'))
        countLabel(manager.uploadCount, 'POS Upload'),
      if (fields.shows('customer_count'))
        countLabel(manager.customerCount, 'customer'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: onToggle != null,
        expanded: isExpanded,
        child: Material(
          color: s.fg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: s.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _Rank(manager.rank),
                      const SizedBox(width: AppSpace.s3),
                      Expanded(
                        child: Text(
                          manager.label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: s.text,
                          ),
                        ),
                      ),
                      Icon(
                        isExpanded ? Icons.expand_less : Icons.expand_more,
                        color: s.textSubtle,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _money(manager, manager.totalAmount),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: s.text,
                          ),
                        ),
                      ),
                      if (fields.shows('share'))
                        Text(
                          '${manager.share.toStringAsFixed(1)}%',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: s.textMuted,
                          ),
                        ),
                    ],
                  ),
                  if (fields.shows('share')) ...[
                    const SizedBox(height: AppSpace.s2),
                    // The percentage above says the same in text.
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: (manager.share / 100).clamp(0, 1),
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(AppRadius.full),
                        backgroundColor: s.subtle,
                        color: manager.isUnassigned
                            ? s.borderStrong
                            : s.primary,
                      ),
                    ),
                  ],
                  if (counts.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.s2),
                    Text(
                      counts.join(' · '),
                      style: TextStyle(fontSize: 13, color: s.textMuted),
                    ),
                  ],
                  _TopItems(node: manager, fields: fields),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One customer of the manager above it.
class CustomerSalesTile extends StatelessWidget {
  const CustomerSalesTile({
    super.key,
    required this.customer,
    required this.fields,
  });

  final SalesNode customer;
  final FieldsState fields;

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final details = [
      if (fields.shows('upload_count'))
        countLabel(customer.uploadCount, 'POS Upload'),
      if (fields.shows('share')) '${customer.share.toStringAsFixed(1)}%',
    ];
    return Container(
      margin: const EdgeInsets.only(left: AppSpace.s4, bottom: AppSpace.s2),
      padding: const EdgeInsets.all(AppSpace.s3),
      decoration: BoxDecoration(
        color: s.fg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: s.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            customer.label,
            style: TextStyle(fontWeight: FontWeight.w600, color: s.text),
          ),
          const SizedBox(height: AppSpace.s1),
          Text(
            [
              _money(customer, customer.totalAmount),
              ...details,
            ].join(' · '),
            style: TextStyle(fontSize: 13, color: s.textMuted),
          ),
          if (customer.note case final note?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s1),
              child: Text(
                note,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: dark ? AppColors.orange300 : AppColors.orange700,
                ),
              ),
            ),
          _TopItems(node: customer, fields: fields),
        ],
      ),
    );
  }
}

class _Rank extends StatelessWidget {
  const _Rank(this.rank);

  final int? rank;

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    final first = rank == 1;
    return Container(
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: first ? s.primary : s.subtle,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          rank?.toString() ?? '–',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: first ? s.onPrimary : s.textMuted,
          ),
        ),
      ),
    );
  }
}

/// The item sold most: by amount and, as it often differs, by pieces.
class _TopItems extends StatelessWidget {
  const _TopItems({required this.node, required this.fields});

  final SalesNode node;
  final FieldsState fields;

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    Widget line(String key, String item, String value) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            fields.label(key) ?? '',
            style: TextStyle(fontSize: 12, color: s.textMuted),
          ),
          Text.rich(
            TextSpan(
              text: item,
              style: TextStyle(fontWeight: FontWeight.w600, color: s.text),
              children: [
                TextSpan(
                  text: '  $value',
                  style: TextStyle(
                    fontWeight: FontWeight.w400,
                    color: s.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (node.topItem case final item? when fields.shows('top_item'))
          line('top_item', item, _money(node, node.topItemAmount)),
        if (node.topItemByQty case final item?
            when fields.shows('top_item_by_qty'))
          line(
            'top_item_by_qty',
            item,
            '${FormattingHelper.formatQtyGrouped(node.topItemQty)} pcs',
          ),
      ],
    );
  }
}
