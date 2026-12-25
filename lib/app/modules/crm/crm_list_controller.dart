import 'dart:async';

import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/data/models/global_search_item.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';

/// Paging, search, stage chips and sorting for a list of leads or deals.
///
/// It never filters by owner or team: the server already returns only the
/// records this user may see.
abstract class CrmListController<T> extends GetxController {
  final CrmProvider crm = Get.find<CrmProvider>();

  static const _limit = 20;

  String get doctype;
  List<String> get listFields;
  List<String> get searchFields;

  /// Label → `order_by`. The first is the default.
  Map<String, String> get sortOptions;

  /// Always sent, and not shown as a filter.
  Map<String, dynamic> get fixedFilters => const {};

  String get formRoute;
  T parse(Map<String, dynamic> json);
  String nameOf(T row);

  /// What the search page shows for [row]: its title, then what tells it apart.
  (String title, List<String> details) summaryOf(T row);

  /// Whether [row], read again after its form closed, still belongs here.
  bool belongs(T row) => true;

  final rows = <T>[].obs;
  final stages = <CrmStatus>[].obs;
  final activeFilters = <String, dynamic>{}.obs;
  final searchQuery = ''.obs;
  late final sort = sortOptions.keys.first.obs;
  final isLoading = true.obs;
  final isFetchingMore = false.obs;
  final hasMore = true.obs;
  final loadError = RxnString();

  /// User id → full name, for the owner on each card.
  final userNames = <String, String>{}.obs;

  Timer? _searchDebounce;

  /// Raised by every new first page, so an answer to an older one is dropped.
  int _generation = 0;

  bool get isFiltered =>
      activeFilters.isNotEmpty || searchQuery.value.trim().isNotEmpty;

  @override
  void onInit() {
    super.onInit();
    fetch(clear: true);
    _loadStages();
    _loadUserNames();
  }

  @override
  void onClose() {
    _generation++;
    _searchDebounce?.cancel();
    super.onClose();
  }

  // Without these two the list still works, only plainer.
  Future<void> _loadStages() async {
    try {
      stages.assignAll(await crm.statuses(doctype));
    } catch (_) {}
  }

  Future<void> _loadUserNames() async {
    try {
      userNames.assignAll({
        for (final user in await crm.crmUsers()) user.id: user.name,
      });
    } catch (_) {}
  }

  String ownerLabel(String user) => userNames[user] ?? user;

  CrmStatus? stageOf(String status) =>
      stages.firstWhereOrNull((stage) => stage.name == status);

  Future<void> fetch({bool isLoadMore = false, bool clear = false}) async {
    if (isLoadMore &&
        (isLoading.value || isFetchingMore.value || !hasMore.value)) {
      return;
    }
    _searchDebounce?.cancel();
    final generation = isLoadMore ? _generation : ++_generation;
    if (isLoadMore) {
      isFetchingMore.value = true;
    } else {
      isLoading.value = true;
      isFetchingMore.value = false;
      loadError.value = null;
    }
    final query = searchQuery.value.trim();
    try {
      final response = await crm.list(
        doctype,
        fields: listFields,
        limit: _limit,
        limitStart: isLoadMore ? rows.length : 0,
        filters: {...fixedFilters, ...activeFilters},
        orFilters: query.isEmpty ? null : _matching(query),
        orderBy: sortOptions[sort.value]!,
      );
      if (generation != _generation) return;
      final page = crmRows(
        response.data is Map ? response.data['data'] : null,
      ).map(parse).toList();
      hasMore.value = page.length >= _limit;
      if (isLoadMore) {
        // A record saved meanwhile can move between pages; show it once.
        final known = rows.map(nameOf).toSet();
        rows.addAll(page.where((row) => !known.contains(nameOf(row))));
      } else {
        rows.assignAll(page);
      }
    } catch (error) {
      if (generation != _generation) return;
      if (isLoadMore) {
        AppNotification.error(crmErrorText(error));
      } else {
        rows.clear();
        hasMore.value = false;
        loadError.value = crmErrorText(error);
      }
    } finally {
      if (generation == _generation) {
        isLoading.value = false;
        isFetchingMore.value = false;
      }
    }
  }

  Map<String, dynamic> _matching(String query) => {
    for (final field in searchFields) field: ['like', '%$query%'],
  };

  /// The search page's suggestions. They look in the same fields as the list,
  /// so that a phone number or company it finds is not called missing.
  Future<List<GlobalSearchItem>> suggest(String _, String query) async {
    final response = await crm.list(
      doctype,
      fields: listFields,
      limit: _limit,
      limitStart: 0,
      filters: fixedFilters,
      orFilters: _matching(query.trim()),
      orderBy: sortOptions.values.first,
    );
    return [
      for (final json in crmRows(
        response.data is Map ? response.data['data'] : null,
      ))
        _suggestion(json),
    ];
  }

  GlobalSearchItem _suggestion(Map<String, dynamic> json) {
    final row = parse(json);
    final (title, details) = summaryOf(row);
    final shown = {...details.where((text) => text.isNotEmpty)}..remove(title);
    return GlobalSearchItem(
      id: nameOf(row),
      title: title,
      subtitle: shown.isEmpty ? null : shown.join(' · '),
      rawData: json,
    );
  }

  void onSearchChanged(String value) {
    if (value.trim() == searchQuery.value.trim()) return;
    searchQuery.value = value;
    _generation++;
    isLoading.value = true;
    isFetchingMore.value = false;
    rows.clear();
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 500),
      () => fetch(clear: true),
    );
  }

  void clearSearch() {
    searchQuery.value = '';
    fetch(clear: true);
  }

  /// One stage at a time; choosing the active one clears it.
  void toggleStage(String name) {
    if (activeFilters['status'] == name) {
      activeFilters.remove('status');
    } else {
      activeFilters['status'] = name;
    }
    rows.clear();
    fetch(clear: true);
  }

  void setSort(String label) {
    if (sort.value == label) return;
    sort.value = label;
    rows.clear();
    fetch(clear: true);
  }

  void clearFilters() {
    activeFilters.clear();
    clearSearch();
  }

  Future<void> open(T row) async {
    final name = nameOf(row);
    await Get.toNamed(formRoute, arguments: {'name': name, 'mode': 'view'});
    await refreshRow(name);
  }

  Future<void> openNew() async {
    await Get.toNamed(formRoute, arguments: {'name': '', 'mode': 'new'});
    if (!isClosed) await fetch(clear: true);
  }

  /// Reads one record again, keeping the scroll position. One that is gone,
  /// or was given to someone else, leaves the list.
  Future<void> refreshRow(String name) async {
    if (isClosed) return;
    T? fresh;
    try {
      final response = await crm.get(doctype, name);
      final data = response.data is Map ? response.data['data'] : null;
      if (data is Map) fresh = parse(Map<String, dynamic>.from(data));
    } catch (error) {
      if (!crmNoAccess(error)) return;
    }
    if (isClosed) return;
    final index = rows.indexWhere((row) => nameOf(row) == name);
    if (index < 0) return;
    if (fresh == null || !belongs(fresh)) {
      rows.removeAt(index);
    } else {
      rows[index] = fresh;
    }
  }
}
