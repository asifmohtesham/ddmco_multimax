import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/global_widgets/app_shell_scaffold.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doc_card_skeleton.dart';
import 'package:multimax/app/modules/global_widgets/doctype_list_header.dart';
import 'package:multimax/app/modules/global_widgets/filter_chip_widget.dart';
import 'package:multimax/app/modules/global_widgets/inline_banner.dart';
import 'package:multimax/app/modules/global_widgets/list_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/list_end_footer.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_anchor.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_sheet.dart';
import 'package:multimax/app/modules/global_widgets/report_filter_sheet.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_controller.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_logic.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/widgets/sales_node_cards.dart';

class PosUploadDashboardScreen extends GetView<PosUploadDashboardController> {
  const PosUploadDashboardScreen({super.key});

  static const _filterFields = [
    ReportFilterField(
      key: 'from_date',
      label: 'From Date',
      type: ReportFilterType.datePicker,
      prefixIcon: Icons.calendar_today_outlined,
    ),
    ReportFilterField(
      key: 'to_date',
      label: 'To Date',
      type: ReportFilterType.datePicker,
      prefixIcon: Icons.event_outlined,
    ),
    ReportFilterField(
      key: 'account_manager',
      label: 'Account Manager',
      type: ReportFilterType.doctypeMultiLink,
      prefixIcon: Icons.person_outline,
      linkDoctype: 'User',
    ),
  ];

  void _openFilters(BuildContext context, {String? focusKey}) =>
      showReportFilterSheet(
        context: context,
        focusKey: focusKey,
        title: 'POS Upload Dashboard Filters',
        fields: _filterFields,
        chipGroups: [
          ReportFilterChipGroup(
            key: 'status',
            label: 'Status (none: all but Cancelled)',
            options: [
              for (final status in PosUpload.statuses)
                ReportFilterChipOption(value: status, label: status),
            ],
          ),
        ],
        controllers: controller.filterControllers,
        validate: controller.validateFilters,
        onRun: controller.runReport,
        runBusy: controller.isRunning,
        onClear: () => controller.clearFilters(run: false),
      );

  List<Widget> _filterChips(BuildContext context) => [
    for (final MapEntry(:key, value: label) in controller.activeFilters.entries)
      FilterChipWidget(
        icon: Icons.filter_alt_outlined,
        label: label,
        onDeleted: () => controller.clearFilter(key),
        onTap: () => _openFilters(context, focusKey: key),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    return AppShellScaffold(
      backgroundColor: s.bg,
      body: Obx(() {
        final running = controller.isRunning.value;
        final error = controller.errorMessage.value;
        final stoppedView = controller.isStoppedView;
        final all = controller.managers.toList();
        final shown = controller.visibleManagers;
        final stopped = controller.visibleStopped;
        final fields = controller.fields.state.value;
        final rows = <({Object id, Object? parent, Widget child})>[
          if (stoppedView)
            for (final customer in stopped)
              (
                id: customer.id,
                parent: null,
                child: StoppedCustomerCard(customer: customer, fields: fields),
              ),
          if (!stoppedView)
            for (final manager in shown) ...[
              (
                id: manager.id,
                parent: null,
                child: ManagerSalesCard(
                  manager: manager,
                  fields: fields,
                  isExpanded: controller.isExpanded(manager),
                  // A search keeps its matches open.
                  onToggle: controller.isSearching
                      ? null
                      : () => controller.toggle(manager),
                ),
              ),
              if (controller.isExpanded(manager))
                for (final customer in manager.customers)
                  (
                    id: customer.id,
                    parent: manager.id,
                    child: CustomerSalesTile(
                      customer: customer,
                      fields: fields,
                    ),
                  ),
            ],
        ];
        final parents = {for (final row in rows) row.id: row.parent};
        return RefreshIndicator(
          onRefresh: controller.runReport,
          color: s.primary,
          child: ReportFieldsResults(
            controller: controller.fields,
            scrollController: controller.scrollController,
            occurrenceIds: [for (final row in rows) row.id],
            result: (
              controller.resultRevision.value,
              controller.searchQuery.value,
              controller.view.value,
            ),
            fallbacks: (id) => [?parents[id]],
            builder: (context, anchors) => Scrollbar(
              controller: controller.scrollController,
              child: CustomScrollView(
                controller: controller.scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  anchors.header(
                    DocTypeListHeader(
                      title: PosUploadDashboardController.title,
                      automaticallyImplyLeading: false,
                      searchQuery: controller.searchQuery,
                      onSearchChanged: controller.searchQuery.call,
                      onSearchClear: () => controller.searchQuery.value = '',
                      activeFilters: controller.activeFilters,
                      onFilterTap: () => _openFilters(context),
                      filterChipsBuilder: _filterChips,
                      onClearAllFilters: controller.clearFilters,
                      extraActionsKey: running,
                      extraActions: [
                        ReportFieldsAction(controller: controller.fields),
                        AsyncIconButton(
                          busy: controller.isRunning,
                          onPressed: controller.runReport,
                          icon: const Icon(Icons.refresh),
                          tooltip: 'Refresh',
                        ),
                      ],
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _ViewSwitch(
                      value: controller.view.value,
                      onSelected: controller.selectView,
                    ),
                  ),
                  if (!stoppedView)
                    SliverToBoxAdapter(
                      child: _PeriodChips(
                        value: controller.period.value,
                        onSelected: controller.selectPeriod,
                      ),
                    ),
                  if (running)
                    const SliverToBoxAdapter(child: DocCardSkeletonList())
                  else if (error != null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _ErrorState(
                        message: error,
                        onRetry: controller.runReport,
                      ),
                    )
                  else if (controller.hasResult.value && rows.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: ListEmptyState(
                        hasActiveFilters:
                            controller.isSearching ||
                            controller.activeFilters.isNotEmpty,
                        emptyIcon: stoppedView
                            ? Icons.person_off_outlined
                            : Icons.leaderboard_outlined,
                        emptyTitle: stoppedView
                            ? 'No one stopped buying'
                            : 'No POS Uploads',
                        emptyMessage: stoppedView
                            ? 'Every customer has a recent POS Upload.'
                            : 'There are none in this period.',
                        filteredTitle: 'No matches',
                        filteredMessage: stoppedView
                            ? 'No customer or account manager matches.'
                            : 'No account manager or customer matches.',
                        onClearFilters: () {
                          controller.searchQuery.value = '';
                          if (controller.activeFilters.isNotEmpty) {
                            controller.clearFilters();
                          }
                        },
                        onReload: controller.runReport,
                      ),
                    )
                  else if (rows.isNotEmpty) ...[
                    if (!controller.isSearching)
                      SliverToBoxAdapter(
                        child: stoppedView
                            ? _StoppedSummary(
                                customers: controller.stopped.toList(),
                                since: controller.stoppedSince.value,
                                note: controller.serverNote.value,
                              )
                            : _Summary(
                                managers: all,
                                comparison: controller.comparison.value,
                                topCustomers: controller.topCustomers.value,
                                target: controller.target.value,
                                note: controller.serverNote.value,
                              ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      sliver: SliverList.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, index) => anchors.row(
                          rows[index].id,
                          index,
                          rows[index].child,
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: ListEndFooter(
                        hasMore: false,
                        bottomPadding: MediaQuery.paddingOf(context).bottom,
                        label: stoppedView
                            ? _stoppedEndLabel(stopped)
                            : _endLabel(shown),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  /// Totals of the customers shown, also when searching: each is whole.
  String _stoppedEndLabel(List<StoppedCustomer> shown) {
    final amount = shown.fold<double>(0, (sum, c) => sum + c.totalAmount);
    return 'End of list\n${countLabel(shown.length, 'customer')} · '
        '${shown.first.currency} ${FormattingHelper.formatAmount(amount)}';
  }

  /// A search shows only some customers of a manager, so it gets no totals.
  String _endLabel(List<SalesNode> shown) {
    if (controller.isSearching) return 'End of list';
    final total = _totals(shown);
    return 'End of list\n${countLabel(total.uploads, 'POS Upload')} · '
        '${total.currency} ${FormattingHelper.formatAmount(total.amount)}';
  }
}

({double amount, int uploads, String currency}) _totals(
  List<SalesNode> managers,
) => (
  amount: managers.fold(0, (sum, m) => sum + m.totalAmount),
  uploads: managers.fold(0, (sum, m) => sum + m.uploadCount),
  currency: managers.first.currency,
);

class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.value, required this.onSelected});

  final DashboardView value;
  final ValueChanged<DashboardView> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<DashboardView>(
        segments: [
          for (final view in DashboardView.values)
            ButtonSegment(value: view, label: Text(view.label)),
        ],
        selected: {value},
        showSelectedIcon: false,
        onSelectionChanged: (choice) => onSelected(choice.single),
      ),
    ),
  );
}

class _PeriodChips extends StatelessWidget {
  const _PeriodChips({required this.value, required this.onSelected});

  final SalesPeriod? value;
  final ValueChanged<SalesPeriod> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final period in SalesPeriod.values)
          ChoiceChip(
            label: Text(period.label),
            selected: value == period,
            onSelected: (_) => onSelected(period),
            visualDensity: VisualDensity.compact,
          ),
      ],
    ),
  );
}

/// Total against the period before, first place, the top 10 customers'
/// share, and how much has no Account Manager.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.managers,
    required this.comparison,
    required this.topCustomers,
    required this.target,
    required this.note,
  });

  final List<SalesNode> managers;
  final SalesComparison? comparison;
  final TopCustomersShare? topCustomers;
  final SalesTarget? target;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    final total = _totals(managers);
    final first = managers.firstWhereOrNull((m) => m.rank == 1);
    final unassigned = managers.firstWhereOrNull((m) => m.isUnassigned);
    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.all(AppSpace.s4),
          decoration: BoxDecoration(
            color: s.fg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: s.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total Amount',
                style: TextStyle(fontSize: 13, color: s.textMuted),
              ),
              Text(
                '${total.currency} '
                '${FormattingHelper.formatAmount(total.amount)}',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: s.text,
                ),
              ),
              const SizedBox(height: AppSpace.s1),
              Text(
                [
                  countLabel(total.uploads, 'POS Upload'),
                  if (first != null) 'Highest: ${first.label}',
                ].join(' · '),
                style: TextStyle(fontSize: 13, color: s.textMuted),
              ),
              if (comparison case final c?)
                _ComparisonLine(comparison: c, currency: total.currency),
              if (target case final t?)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s1),
                  child: Text(
                    '${targetLabel(total.currency, t.target, t.achievedPercent)}'
                    ' (${countLabel(t.managerCount, 'account manager')})',
                    style: TextStyle(fontSize: 13, color: s.textMuted),
                  ),
                ),
              if (topCustomers case final top? when top.customerCount > 10)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s1),
                  child: Text(
                    'Top 10 of ${countLabel(top.customerCount, 'customer')}: '
                    '${top.share.toStringAsFixed(1)}% of sales',
                    style: TextStyle(fontSize: 13, color: s.textMuted),
                  ),
                ),
            ],
          ),
        ),
        if (unassigned != null)
          InlineBanner(
            visible: true,
            type: BannerType.warning,
            message:
                '${unassigned.share.toStringAsFixed(1)}% of sales has no '
                'account manager'
                '${unassignedCouldChangeFirst(managers) ? ', enough to change first place.' : '.'}',
          ),
        if (note != null) InlineBanner(visible: true, message: note!),
      ],
    );
  }
}

/// "+8.2% from AED 1,000 (1 Nov – 17 Nov 2026)", or why there is none.
class _ComparisonLine extends StatelessWidget {
  const _ComparisonLine({required this.comparison, required this.currency});

  final SalesComparison comparison;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    final muted = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w400,
      color: s.textMuted,
    );
    final (from, to) = (comparison.from, comparison.to);
    if (from == null || to == null) {
      return comparison.note == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: AppSpace.s1),
              child: Text(comparison.note!, style: muted),
            );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final change = comparison.changeAmount ?? 0;
    final percent = comparison.changePercent;
    final ink = change > 0
        ? context.successInk
        : change < 0
        ? (dark ? AppColors.red300 : AppColors.red700)
        : s.textMuted;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s1),
      child: Text.rich(
        TextSpan(
          text: percent != null
              ? percentChange(percent)
              : (change > 0 ? 'New' : '0.0%'),
          style: TextStyle(fontWeight: FontWeight.w600, color: ink),
          children: [
            TextSpan(
              text:
                  ' from $currency '
                  '${FormattingHelper.formatAmount(comparison.previousTotal)} '
                  '(${dayLabel(from)} – ${dayLabel(to)})',
              style: muted,
            ),
          ],
        ),
        style: const TextStyle(fontSize: 13),
      ),
    );
  }
}

/// How many stopped buying, what they bought before, and since when.
class _StoppedSummary extends StatelessWidget {
  const _StoppedSummary({
    required this.customers,
    required this.since,
    required this.note,
  });

  final List<StoppedCustomer> customers;
  final StoppedSince? since;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final s = context.scheme;
    final amount = customers.fold<double>(0, (sum, c) => sum + c.totalAmount);
    final cutoff = since?.cutoff;
    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.all(AppSpace.s4),
          decoration: BoxDecoration(
            color: s.fg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: s.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Stopped buying',
                style: TextStyle(fontSize: 13, color: s.textMuted),
              ),
              Text(
                countLabel(customers.length, 'customer'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: s.text,
                ),
              ),
              const SizedBox(height: AppSpace.s1),
              Text(
                [
                  '${customers.first.currency} '
                      '${FormattingHelper.formatAmount(amount)} bought before',
                  if (cutoff != null)
                    'no POS Upload after ${dayLabel(cutoff)}'
                        '${since!.months > 0 ? ' (${since!.months} months)' : ''}',
                ].join(' · '),
                style: TextStyle(fontSize: 13, color: s.textMuted),
              ),
            ],
          ),
        ),
        if (note != null) InlineBanner(visible: true, message: note!),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.scheme.textMuted),
          ),
          const SizedBox(height: 24),
          FilledButton.tonalIcon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}
