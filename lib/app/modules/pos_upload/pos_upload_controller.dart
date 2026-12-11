import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/customer_model.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/providers/customer_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/modules/global_widgets/document_print_sheet.dart';

class PosUploadController extends GetxController {
  final PosUploadProvider _provider = Get.find<PosUploadProvider>();
  final CustomerProvider _customerProvider = Get.find<CustomerProvider>();

  var isLoading = true.obs;
  var isFetchingMore = false.obs;
  var hasMore = true.obs;
  var posUploads = <PosUpload>[].obs;
  final int _limit = 20;
  int _currentPage = 0;
  int _fetchGeneration = 0;

  var expandedUploadName = ''.obs;
  var isLoadingDetails = false.obs;
  final _detailedUploadsCache = <String, PosUpload>{}.obs;

  final activeFilters = <String, dynamic>{}.obs;
  var sortField = 'modified'.obs;
  var sortOrder = 'desc'.obs;

  // Search
  var searchQuery = ''.obs;

  // Customer list for filter picker
  var customers = <CustomerEntry>[].obs;
  var isFetchingCustomers = false.obs;

  /// The row whose print sheet is being prepared (long-press), or null.
  final printBusyName = RxnString();

  PosUpload? get detailedUpload =>
      _detailedUploadsCache[expandedUploadName.value];

  @override
  void onInit() {
    super.onInit();
    fetchPosUploads();
    fetchCustomers();
    // States the server workflow adds get a filter chip and their colour.
    unawaited(_provider.loadWorkflowStates());
    debounce(searchQuery, (_) => fetchPosUploads(clear: true),
        time: const Duration(milliseconds: 500));
  }

  // ── Customers ─────────────────────────────────────────────────────────────

  Future<void> fetchCustomers() async {
    if (isFetchingCustomers.value) return;
    isFetchingCustomers.value = true;
    try {
      final response = await _customerProvider.getCustomers(limit: 0);
      if (response.statusCode == 200 && response.data['data'] != null) {
        final List<dynamic> data = response.data['data'];
        customers.value =
            data.map((json) => CustomerEntry.fromJson(json)).toList();
      }
    } catch (_) {
    } finally {
      isFetchingCustomers.value = false;
    }
  }

  // ── Print (long-press a row) ──────────────────────────────────────────────

  /// Opens the print sheet for [name] after the server confirms the user may
  /// print it. One row at a time: a long-press while another row is busy is
  /// ignored.
  Future<void> printFromList(BuildContext context, String name) async {
    if (printBusyName.value != null) return;
    printBusyName.value = name;
    try {
      await startDocumentPrint(context, doctype: 'POS Upload', name: name);
    } finally {
      printBusyName.value = null;
    }
  }

  // ── Search ────────────────────────────────────────────────────────────────

  void onSearchChanged(String val) => searchQuery.value = val;

  // ── Filters ───────────────────────────────────────────────────────────────

  void applyFilters(Map<String, dynamic> filters) {
    activeFilters.value = filters;
    fetchPosUploads(isLoadMore: false, clear: true);
  }

  void clearFilters() {
    activeFilters.clear();
    if (searchQuery.value.isEmpty) {
      fetchPosUploads(isLoadMore: false, clear: true);
    } else {
      searchQuery.value = '';
    }
  }

  void removeFilter(String key) {
    activeFilters.remove(key);
    fetchPosUploads(isLoadMore: false, clear: true);
  }

  /// Tap-to-filter from a list card's status pill. Tapping the status that
  /// is already active clears the filter (toggle); any other status
  /// replaces it. Other active filters are preserved.
  void toggleStatusFilter(String status) {
    if (activeFilters['status'] == status) {
      activeFilters.remove('status');
    } else {
      activeFilters['status'] = status;
    }
    fetchPosUploads(isLoadMore: false, clear: true);
  }

  void setSort(String field, String order) {
    sortField.value = field;
    sortOrder.value = order;
    fetchPosUploads(isLoadMore: false, clear: true);
  }

  // ── Data ──────────────────────────────────────────────────────────────────

  Future<void> fetchPosUploads(
      {bool isLoadMore = false, bool clear = false}) =>
      _fetchPosUploads(isLoadMore: isLoadMore, clear: clear);

  Future<void> refreshAfterDeliveryAction(String name) {
    _detailedUploadsCache.remove(name);
    return _fetchPosUploads(pageCount: _currentPage == 0 ? 1 : _currentPage);
  }

  Future<void> _fetchPosUploads({
    bool isLoadMore = false,
    bool clear = false,
    int pageCount = 1,
  }) async {
    if (isClosed ||
        (isLoadMore &&
            (isLoading.value || isFetchingMore.value || !hasMore.value))) {
      return;
    }
    final generation = ++_fetchGeneration;
    bool isCurrent() => !isClosed && generation == _fetchGeneration;
    final startPage = isLoadMore ? _currentPage : 0;
    final limit = _limit * pageCount;
    if (isLoadMore) {
      isFetchingMore.value = true;
    } else {
      isFetchingMore.value = false;
      isLoading.value = true;
      if (clear) {
        posUploads.clear();
        _currentPage = 0;
        hasMore.value = true;
      }
    }

    try {
      final Map<String, dynamic> queryFilters = Map.from(activeFilters);
      if (queryFilters['status'] == 'Pending') {
        queryFilters['status'] = [
          'in',
          ['Pending', ''],
        ];
      }
      if (searchQuery.value.isNotEmpty) {
        queryFilters['name'] = ['like', '%${searchQuery.value}%'];
      }

      final response = await _provider.getPosUploads(
        limit: limit,
        limitStart: startPage * _limit,
        filters: queryFilters,
        orderBy: '${sortField.value} ${sortOrder.value}',
      );
      if (!isCurrent()) return;
      if (response.statusCode == 200 && response.data['data'] != null) {
        final List<dynamic> data = response.data['data'];
        final newUploads =
        data.map((json) => PosUpload.fromJson(json)).toList();

        hasMore.value = newUploads.length == limit;

        if (isLoadMore) {
          posUploads.addAll(newUploads);
        } else {
          posUploads.value = newUploads;
        }
        _currentPage = startPage + pageCount;
      } else {
        AppNotification.error('Failed to fetch POS uploads');
      }
    } catch (e) {
      if (isCurrent()) AppNotification.error(e.toString());
    } finally {
      if (isCurrent()) {
        if (isLoadMore) {
          isFetchingMore.value = false;
        } else {
          isLoading.value = false;
        }
      }
    }
  }

  Future<void> _fetchAndCacheUploadDetails(String name) async {
    if (_detailedUploadsCache.containsKey(name)) return;
    isLoadingDetails.value = true;
    try {
      final response = await _provider.getPosUpload(name);
      if (response.statusCode == 200 && response.data['data'] != null) {
        final upload = PosUpload.fromJson(response.data['data']);
        _detailedUploadsCache[name] = upload;
      }
    } catch (_) {
    } finally {
      isLoadingDetails.value = false;
    }
  }

  void toggleExpand(String name) {
    if (expandedUploadName.value == name) {
      expandedUploadName.value = '';
    } else {
      expandedUploadName.value = name;
      _fetchAndCacheUploadDetails(name);
    }
  }
}
