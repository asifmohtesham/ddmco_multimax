import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/data/utils/report_error.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_controller.dart';
import 'package:multimax/app/modules/global_widgets/report_filter_sheet.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_fields.dart';
import 'package:multimax/app/modules/selling/reports/pos_upload_dashboard/pos_upload_dashboard_logic.dart';

/// POS Upload sales per Account Manager, from the Script Report
/// [reportName]. Grouping, ranking and customer matching are the server's;
/// see docs/pos_upload_dashboard.md.
class PosUploadDashboardController extends GetxController {
  PosUploadDashboardController({DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const reportName = 'POS Upload by Account Manager';
  static const title = 'POS Upload Dashboard';

  final DateTime Function() _now;
  final ApiProvider _api = Get.find<ApiProvider>();

  late final fields = ScopedReportFieldsController.forReport(
    posUploadDashboardFields,
  );
  late final Worker _ownerWorker;
  final scrollController = ScrollController();

  final filterControllers = {
    for (final key in const [
      'from_date',
      'to_date',
      'account_manager',
      'status',
    ])
      key: TextEditingController(),
  };

  /// The period the dates stand for; null when they were picked by hand.
  final period = Rxn<SalesPeriod>(SalesPeriod.thisYear);
  final view = DashboardView.managers.obs;
  final activeFilters = <String, String>{}.obs;
  final searchQuery = ''.obs;

  final isRunning = false.obs;
  final hasResult = false.obs;
  final errorMessage = RxnString();

  /// The server's own remark, e.g. uploads left out for their currency.
  final serverNote = RxnString();
  final managers = <SalesNode>[].obs;

  /// The period before, or why there is none; null on an older report.
  final comparison = Rxn<SalesComparison>();
  final topCustomers = Rxn<TopCustomersShare>();
  final target = Rxn<SalesTarget>();
  final stopped = <StoppedCustomer>[].obs;
  final stoppedSince = Rxn<StoppedSince>();
  final expanded = <String>{}.obs;
  final resultRevision = 0.obs;
  var _request = 0;
  var _started = false;

  List<SalesNode> get visibleManagers =>
      searchSalesNodes(managers, searchQuery.value);

  List<StoppedCustomer> get visibleStopped =>
      searchStoppedCustomers(stopped, searchQuery.value);

  bool get isStoppedView => view.value == DashboardView.stopped;

  bool get isSearching => searchQuery.value.trim().isNotEmpty;

  /// A search opens every manager it found, to show the matches.
  bool isExpanded(SalesNode manager) =>
      isSearching || expanded.contains(manager.id);

  void toggle(SalesNode manager) {
    if (!expanded.remove(manager.id)) expanded.add(manager.id);
  }

  @override
  void onInit() {
    super.onInit();
    _applyPeriod(SalesPeriod.thisYear);
    var owner = fields.ownerGeneration;
    _ownerWorker = ever(fields.state, (_) {
      if (owner == fields.ownerGeneration) return;
      owner = fields.ownerGeneration;
      // Another user or site: never leave the previous one's figures up.
      if (_started) unawaited(_run());
    });
  }

  @override
  void onReady() {
    super.onReady();
    unawaited(_start());
  }

  Future<void> _start() async {
    await fields.bind();
    if (isClosed) return;
    _started = true;
    await runReport();
  }

  @override
  void onClose() {
    _request++;
    _ownerWorker.dispose();
    fields.dispose();
    scrollController.dispose();
    for (final controller in filterControllers.values) {
      controller.dispose();
    }
    super.onClose();
  }

  // ── Filters ─────────────────────────────────────────────────────────────

  Future<void> selectPeriod(SalesPeriod value) {
    _applyPeriod(value);
    return _run();
  }

  /// Like a period, the newest choice wins over a run in progress.
  Future<void> selectView(DashboardView value) async {
    if (view.value == value) return;
    view.value = value;
    await _run();
  }

  void _applyPeriod(SalesPeriod value) {
    final range = value.range(_now());
    filterControllers['from_date']!.text = _day(range.from);
    filterControllers['to_date']!.text = _day(range.to);
    period.value = value;
  }

  String _filter(String key) => filterControllers[key]!.text.trim();

  /// Removes one filter. A hand-picked date goes back to this year.
  Future<void> clearFilter(String key) {
    if (key == 'from_date' || key == 'to_date') {
      _applyPeriod(SalesPeriod.thisYear);
    } else {
      filterControllers[key]?.clear();
    }
    return _run();
  }

  /// Back to this year, every manager. [run] is false inside the filter
  /// sheet, where Run Report follows.
  void clearFilters({bool run = true}) {
    filterControllers['account_manager']!.clear();
    filterControllers['status']!.clear();
    _applyPeriod(SalesPeriod.thisYear);
    if (run) unawaited(_run());
  }

  /// An inline message for the filter sheet, or null.
  String? validateFilters() {
    final from = DateTime.tryParse(_filter('from_date'));
    final to = DateTime.tryParse(_filter('to_date'));
    return from != null && to != null && from.isAfter(to)
        ? 'From Date is after To Date.'
        : null;
  }

  bool _matches(SalesPeriod? candidate) {
    if (candidate == null) return false;
    final range = candidate.range(_now());
    return _day(range.from) == _filter('from_date') &&
        _day(range.to) == _filter('to_date');
  }

  static String _day(DateTime? date) =>
      date == null ? '' : FormattingHelper.formatDate(date);

  void _rebuildActiveFilters() {
    final names = splitMultiValue(_filter('account_manager'));
    activeFilters.assignAll({
      // The period chips already show a one-tap period. "Stopped buying"
      // always looks back from today, so dates do not apply to it.
      if (period.value == null && !isStoppedView) ...{
        if (_filter('from_date').isNotEmpty)
          'from_date': 'From ${_filter('from_date')}',
        if (_filter('to_date').isNotEmpty)
          'to_date': 'To ${_filter('to_date')}',
      },
      if (names.isNotEmpty)
        'account_manager': names.length == 1
            ? names.single
            : 'Account Managers: ${names.length}',
      if (_filter('status').isNotEmpty) 'status': _filter('status'),
    });
  }

  Map<String, dynamic> get reportFilters => {
    if (view.value.reportView case final reportView?)
      'view': reportView
    else ...{
      for (final key in const ['from_date', 'to_date'])
        if (_filter(key).isNotEmpty) key: _filter(key),
      if (period.value?.compareBy case final unit?) 'compare_by': unit,
    },
    if (splitMultiValue(_filter('account_manager')) case final names
        when names.isNotEmpty)
      'account_manager': names,
    if (_filter('status').isNotEmpty) 'status': [_filter('status')],
  };

  // ── Run ─────────────────────────────────────────────────────────────────

  Future<void> runReport() async {
    if (isRunning.value) return;
    // Keep a tapped period while its dates stand: on 1 January, say, "This
    // month" and "This year" are the same days.
    if (!_matches(period.value)) {
      period.value = SalesPeriod.values.firstWhereOrNull(_matches);
    }
    await _run();
  }

  /// The newest request wins, so a period tapped during a run is not lost.
  Future<void> _run() async {
    final request = ++_request;
    final asked = view.value;
    _rebuildActiveFilters();
    _clearResult();
    isRunning.value = true;
    bool stale() => isClosed || request != _request;
    try {
      final response = await _api.getReport(reportName, filters: reportFilters);
      if (stale()) return;
      final message = response.data is Map ? response.data['message'] : null;
      final result = message is Map ? message['result'] : null;
      if (message is! Map || result is! List) {
        throw const FormatException('Missing report result');
      }
      final columns = message['columns'];
      fields.replaceDefinition(
        posUploadDashboardFields.withColumns(
          columns is List ? decodeDeskColumns(columns) : null,
        ),
      );
      final note = message['message'];
      final summary = summaryByKey(message['report_summary']);
      if (asked == DashboardView.stopped) {
        // A report from before this view answers with managers instead.
        final since = stoppedSinceFromSummary(summary['stopped_since']);
        if (since == null) {
          throw const FormatException('Report without Stopped Buying');
        }
        stoppedSince.value = since;
        stopped.assignAll(parseStoppedCustomers(result));
      } else {
        comparison.value = SalesComparison.fromSummary(
          summary['previous_period'],
        );
        topCustomers.value = topCustomersFromSummary(summary['top10_share']);
        target.value = targetFromSummary(summary['target']);
        managers.assignAll(parseSalesNodes(result));
      }
      serverNote.value = note is String && note.trim().isNotEmpty ? note : null;
      hasResult.value = true;
    } on FormatException catch (e) {
      if (stale()) return;
      errorMessage.value = e.message == 'Report without Stopped Buying'
          ? 'The server\'s $reportName report is older than this app. '
                'Ask for it to be updated to see who stopped buying.'
          : readableReportError(e, reportName: title);
    } catch (e) {
      if (stale()) return;
      errorMessage.value = readableReportError(e, reportName: title);
    } finally {
      if (!stale()) isRunning.value = false;
    }
  }

  void _clearResult() {
    managers.clear();
    stopped.clear();
    comparison.value = null;
    topCustomers.value = null;
    target.value = null;
    stoppedSince.value = null;
    expanded.clear();
    serverNote.value = null;
    errorMessage.value = null;
    hasResult.value = false;
    resultRevision.value++;
  }
}
