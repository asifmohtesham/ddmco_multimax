import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/utils/formatting_helper.dart';
import 'package:multimax/app/modules/global_widgets/app_shell_scaffold.dart';
import 'package:multimax/app/modules/global_widgets/doctype_list_header.dart';
import 'package:multimax/app/modules/global_widgets/filter_chip_widget.dart';
import 'package:multimax/app/modules/global_widgets/filter_focus.dart';
import 'package:multimax/app/modules/global_widgets/global_search_delegate.dart';
import 'package:multimax/app/modules/global_widgets/list_empty_state.dart';
import 'package:multimax/app/modules/global_widgets/list_end_footer.dart';
import 'package:multimax/app/modules/global_widgets/result_count_pill.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_controller.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_open_age.dart';
import 'package:multimax/app/modules/pos_upload/widgets/pos_upload_filter_bottom_sheet.dart';
import 'package:multimax/app/modules/pos_upload/widgets/pos_upload_open_age_bar.dart';
import 'package:multimax/app/modules/pos_upload/widgets/pos_upload_status_filter_bar.dart';
import 'package:multimax/app/modules/global_widgets/doc_card_skeleton.dart';

class PosUploadScreen extends StatefulWidget {
  const PosUploadScreen({super.key});

  @override
  State<PosUploadScreen> createState() => _PosUploadScreenState();
}

class _PosUploadScreenState extends State<PosUploadScreen> {
  final PosUploadController controller = Get.find();
  final _scrollController = ScrollController();
  final _isFarFromTop = false.obs;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_isBottom &&
        controller.hasMore.value &&
        !controller.isFetchingMore.value) {
      controller.fetchPosUploads(isLoadMore: true);
    }
    final far = _scrollController.hasClients && _scrollController.offset > 80;
    if (_isFarFromTop.value != far) _isFarFromTop.value = far;
  }

  bool get _isBottom {
    if (!_scrollController.hasClients) return false;
    return _scrollController.offset >=
        _scrollController.position.maxScrollExtent * 0.9;
  }

  /// [focusKey] opens the sheet on that filter, ready to edit.
  void _showFilterSheet({String? focusKey}) {
    Get.bottomSheet(
      FilterFocusScope.wrap(const PosUploadFilterBottomSheet(),
          focusKey: focusKey),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  List<Widget> _buildActiveFilterChips(BuildContext context) {
    final chips = <Widget>[];
    final f = controller.activeFilters;

    if (controller.searchQuery.value.isNotEmpty) {
      chips.add(_chip(context,
          icon: Icons.search,
          label: 'Search: ${controller.searchQuery.value}',
          onDeleted: () {
            controller.searchQuery.value = '';
            controller.fetchPosUploads(clear: true);
          },
          onTap: () => editListSearch(
            context,
            doctype: 'POS Upload',
            targetRoute: AppRoutes.POS_UPLOAD_FORM,
            searchQuery: controller.searchQuery,
            onSearchChanged: controller.onSearchChanged,
            onSearchClear: () {
              controller.searchQuery.value = '';
              controller.fetchPosUploads(clear: true);
            },
          )));
    }
    final openAgeDays = controller.openAgeDays;
    if (openAgeDays != null) {
      chips.add(_chip(context,
          icon: Icons.hourglass_bottom,
          label: PosUploadOpenAge.label(openAgeDays),
          onDeleted: () => controller.setOpenAge(null),
          onTap: () => showOpenAgeDaysPicker(context, controller)));
    }
    if (f.containsKey('status')) {
      chips.add(_chip(context,
          icon: Icons.flag_outlined,
          label: 'Status: ${f['status']}',
          filterKey: 'status',
          onDeleted: () => controller.removeFilter('status')));
    }
    if (f.containsKey('customer') && f['customer'].toString().isNotEmpty) {
      final match = controller.customers
          .firstWhereOrNull((c) => c.name == f['customer']);
      final display =
      match != null ? match.customerName : f['customer'].toString();
      chips.add(_chip(context,
          icon: Icons.person_outline,
          label: 'Customer: $display',
          filterKey: 'customer',
          onDeleted: () => controller.removeFilter('customer')));
    }
    if (f.containsKey('date')) {
      final dr = f['date'];
      if (dr is List && dr[0] == 'between' && dr[1] is List) {
        final dates = dr[1] as List;
        chips.add(_chip(context,
            icon: Icons.date_range,
            label: '${dates[0]}  →  ${dates[1]}',
            filterKey: 'date',
            onDeleted: () => controller.removeFilter('date')));
      }
    }
    return chips;
  }

  Widget _chip(BuildContext context,
      {required IconData icon,
        required String label,
        required VoidCallback onDeleted,
        String? filterKey,
        VoidCallback? onTap}) {
    // Routes through the shared FilterChipWidget so chip styling stays uniform
    // across every list screen. Tapping the chip edits its filter.
    return FilterChipWidget(
      icon: icon,
      label: label,
      onDeleted: onDeleted,
      onTap: onTap ??
          (filterKey == null
              ? null
              : () => _showFilterSheet(focusKey: filterKey)),
    );
  }

  /// Last change, or with the open-too-long filter on, age and amount.
  String _trailingCaption(String date, String modified, double? amount) {
    if (controller.openAgeDays == null) {
      return FormattingHelper.getRelativeTime(modified);
    }
    final age = controller.ageInDays(date);
    final ageText = age == null ? '' : (age == 1 ? '1 day' : '$age days');
    final amountText =
        amount == null ? '' : FormattingHelper.formatAmount(amount);
    return [ageText, amountText].where((t) => t.isNotEmpty).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final navBarHeight = MediaQuery.of(context).padding.bottom;

    return AppShellScaffold(
      body: RefreshIndicator(
        onRefresh: () => controller.fetchPosUploads(clear: true),
        color: colorScheme.primary,
        backgroundColor: colorScheme.surfaceContainerHighest,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // ── Unified header ─────────────────────────────────────────────────
            DocTypeListHeader(
              title: 'POS Upload',
              automaticallyImplyLeading: false,
              // Must be the module's own doctype — the tapped result id is
              // routed to POS_UPLOAD_FORM as the POS Upload name. Searching
              // 'POS Invoice' here fed invoice ids to the wrong form.
              searchDoctype: 'POS Upload',
              searchRoute: AppRoutes.POS_UPLOAD_FORM,
              searchQuery: controller.searchQuery,
              onSearchChanged: controller.onSearchChanged,
              onSearchClear: () {
                controller.searchQuery.value = '';
                controller.fetchPosUploads(clear: true);
              },
              activeFilters: controller.activeFilters,
              onFilterTap: _showFilterSheet,
              filterChipsBuilder: _buildActiveFilterChips,
              onClearAllFilters: controller.clearFilters,
            ),

            // ── One-tap status facet ───────────────────────────────────────
            const SliverToBoxAdapter(child: PosUploadStatusFilterBar()),

            // ── Result count pill ──────────────────────────────────────────
            // The open-too-long filter shows the count and total of every
            // matching upload instead of the loaded rows.
            SliverToBoxAdapter(
              child: Obx(() {
                if (controller.openAgeDays != null) {
                  return const PosUploadOpenAgeBar();
                }
                if (controller.isLoading.value &&
                    controller.posUploads.isEmpty) {
                  return const SizedBox.shrink();
                }
                return ResultCountPill(
                  count: controller.posUploads.length,
                  hasMore: controller.hasMore.value,
                  hasActiveFilters: controller.activeFilters.isNotEmpty ||
                      controller.searchQuery.value.isNotEmpty,
                  noun: 'upload',
                  icon: Icons.cloud_upload_outlined,
                );
              }),
            ),

            // ── List content ───────────────────────────────────────────────
            Obx(() {
              if (controller.isLoading.value &&
                  controller.posUploads.isEmpty) {
                return const SliverToBoxAdapter(child: DocCardSkeletonList());
              }

              if (controller.posUploads.isEmpty) {
                final hasFilters = controller.activeFilters.isNotEmpty ||
                    controller.searchQuery.value.isNotEmpty;
                return SliverFillRemaining(
                  hasScrollBody: false,
                  child: ListEmptyState(
                    hasActiveFilters: hasFilters,
                    emptyIcon: Icons.cloud_upload_outlined,
                    emptyTitle: 'No POS Uploads',
                    emptyMessage: 'Pull to refresh or create a new upload.',
                    filteredTitle: 'No Matching Uploads',
                    filteredMessage: 'Try adjusting your filters.',
                    onClearFilters: controller.clearFilters,
                    onReload: () => controller.fetchPosUploads(clear: true),
                  ),
                );
              }

              return SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    if (index >= controller.posUploads.length) {
                      return ListEndFooter(
                        hasMore: controller.hasMore.value,
                        bottomPadding: navBarHeight,
                      );
                    }

                    final upload = controller.posUploads[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                            color: colorScheme.outlineVariant),
                      ),
                      color: colorScheme.surfaceContainerLowest,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        title: Text(
                          upload.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 15),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(Icons.person_outline,
                                    size: 14,
                                    color: colorScheme.onSurfaceVariant),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    upload.customer,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: colorScheme.onSurfaceVariant,
                                        fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                // The inner GestureDetector wins the gesture
                                // arena over the ListTile's InkWell, so a tap
                                // on the pill filters instead of navigating.
                                Flexible(
                                  child: Tooltip(
                                    message: 'Filter by ${upload.status}',
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => controller.toggleStatusFilter(
                                        upload.status,
                                      ),
                                      child: StatusPill.posUpload(
                                        status: upload.status,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _trailingCaption(upload.date,
                                      upload.modified, upload.totalAmount),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ],
                        ),
                        trailing: Obx(() {
                          if (controller.printBusyName.value != upload.name) {
                            return Icon(Icons.chevron_right,
                                color: colorScheme.onSurfaceVariant);
                          }
                          return SizedBox(
                            key: const ValueKey('row-print-spinner'),
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.scheme.textSubtle,
                            ),
                          );
                        }),
                        // Long-press prints (docs/document_printing.md).
                        onLongPress: () {
                          if (controller.printBusyName.value != null) return;
                          HapticFeedback.mediumImpact();
                          controller.printFromList(context, upload.name);
                        },
                        onTap: () => Get.toNamed(
                          AppRoutes.POS_UPLOAD_FORM,
                          arguments: {
                            'name': upload.name,
                            'mode': upload.status == 'Pending' ? 'edit' : 'view',
                          },
                        ),
                      ),
                    );
                  },
                  childCount: controller.posUploads.length + 1,
                ),
              );
            }),
          ],
        ),
      ),
      floatingActionButton: Obx(() => _isFarFromTop.value
          ? FloatingActionButton(
              onPressed: () => Get.toNamed(AppRoutes.POS_UPLOAD_FORM,
                  arguments: {'name': '', 'mode': 'new'}),
              tooltip: 'New POS Upload',
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              child: const Icon(Icons.add),
            )
          : FloatingActionButton.extended(
              onPressed: () => Get.toNamed(AppRoutes.POS_UPLOAD_FORM,
                  arguments: {'name': '', 'mode': 'new'}),
              tooltip: 'New POS Upload',
              icon: const Icon(Icons.add),
              label: const Text('New POS Upload'),
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
            )),
    );
  }
}
