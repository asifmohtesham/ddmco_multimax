import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/packing_overview.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_form_controller.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_form_parts.dart';
import 'package:multimax/app/modules/pos_upload/form/widgets/pos_upload_item_card.dart';
import 'package:multimax/app/shared/pos_upload/progress_widgets.dart';

class PosUploadItemsTab extends StatefulWidget {
  final PosUploadFormController controller;
  const PosUploadItemsTab({required this.controller});

  @override
  State<PosUploadItemsTab> createState() => _PosUploadItemsTabState();
}

class _PosUploadItemsTabState extends State<PosUploadItemsTab> {
  // Fix #8 — own TextEditingController for the search field
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final cs = Theme.of(context).colorScheme;

    return Column(
      children: [
        // ── Search bar with clear button (fix #8) ───────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Obx(
            () => TextField(
              controller: _searchCtrl,
              onChanged: ctrl.filterByText,
              decoration: InputDecoration(
                labelText: 'Search Items',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: ctrl.searchQuery.value.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          ctrl.filterByText('');
                        },
                      )
                    : null,
              ),
            ),
          ),
        ),

        // ── Case filter chips (ML/KA only, fix NEW) ──────────────────────────
        Obx(() {
          final options = ctrl.caseOptions;
          if (options.isEmpty) return const SizedBox.shrink();
          final active = ctrl.activeCaseFilter.value;
          return SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: options.length + 1, // +1 for "All" chip
              separatorBuilder: (context, i) => i == 0
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(width: 8),
                        Container(
                          width: 1,
                          height: 26,
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        const SizedBox(width: 8),
                      ],
                    )
                  : const SizedBox(width: 8),
              itemBuilder: (context, i) {
                if (i == 0) {
                  // "All" chip
                  final isAll = active == null;
                  return FilterChip(
                    label: const Text('All Cases'),
                    selected: isAll,
                    onSelected: (_) => ctrl.filterByCase(null),
                    selectedColor: cs.primaryContainer,
                    checkmarkColor: cs.onPrimaryContainer,
                    labelStyle: TextStyle(
                      color: isAll
                          ? cs.onPrimaryContainer
                          : cs.onSurfaceVariant,
                      fontWeight: isAll ? FontWeight.w600 : FontWeight.normal,
                    ),
                  );
                }
                final opt = options[i - 1];
                final isSelected = active == opt;
                return FilterChip(
                  avatar: Icon(
                    Icons.inventory_outlined,
                    size: 14,
                    color: isSelected
                        ? cs.onPrimaryContainer
                        : cs.onSurfaceVariant,
                  ),
                  label: Text(
                    '${opt.label} • ${PosUploadFormController.fmtQty(opt.totalQty)}',
                  ),
                  selected: isSelected,
                  onSelected: (_) => ctrl.filterByCase(isSelected ? null : opt),
                  selectedColor: cs.primaryContainer,
                  checkmarkColor: cs.onPrimaryContainer,
                  labelStyle: TextStyle(
                    color: isSelected
                        ? cs.onPrimaryContainer
                        : cs.onSurfaceVariant,
                    fontWeight: isSelected
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                );
              },
            ),
          );
        }),

        // ── On the Delivery Note or not ────────────────────────────────────
        Obx(() {
          // Read before the early return, so the chips appear with the note.
          final active = ctrl.noteFilter.value;
          ctrl.packing.value;
          if (!ctrl.hasNoteSplit) return const SizedBox.shrink();
          return SizedBox(
            height: 48,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final filter in NoteLineFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(
                          '${filter.label} ${ctrl.noteFilterCount(filter)}',
                        ),
                        selected: active == filter,
                        onSelected: (_) => ctrl.filterByNote(filter),
                        selectedColor: cs.primaryContainer,
                        checkmarkColor: cs.onPrimaryContainer,
                        labelStyle: TextStyle(
                          color: active == filter
                              ? cs.onPrimaryContainer
                              : cs.onSurfaceVariant,
                          fontWeight: active == filter
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }),

        // ── Linked-doc loading indicator ───────────────────────────────────────
        Obx(() {
          final isLoadingLinked = ctrl.isLoadingLinked.value;
          final isLoadingPS = ctrl.isLoadingPackingSlips.value;
          final linkedType = ctrl.linkedDocType.value;

          if (isLoadingLinked || isLoadingPS) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isLoadingLinked
                        ? 'Fetching ${linkedType == LinkedDocType.deliveryNote ? 'Delivery Note' : 'Stock Entry'}…'
                        : 'Fetching Packing Slips…',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
            );
          }

          return const SizedBox.shrink();
        }),

        // ── List ──────────────────────────────────────────────────────────
        Expanded(
          child: Obx(() {
            final items = ctrl.filteredItems;
            final allItems = ctrl.posUpload.value?.items ?? [];
            final hasSearch = ctrl.searchQuery.value.isNotEmpty;
            final hasCase = ctrl.activeCaseFilter.value != null;
            final packing = ctrl.packing.value;
            // The lines left out of this view, one tap away.
            final hidden =
                ctrl.noteFilter.value == NoteLineFilter.onNote &&
                    ctrl.hasNoteSplit &&
                    !hasSearch &&
                    !hasCase
                ? ctrl.noteFilterCount(NoteLineFilter.notOnNote)
                : 0;

            // Fix #7 — rich empty states
            if (items.isEmpty) {
              if (allItems.isEmpty) {
                return const PosUploadEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No items',
                  subtitle: 'This POS Upload has no line items.',
                );
              }
              if (hasCase && hasSearch) {
                return PosUploadEmptyState(
                  icon: Icons.search_off,
                  title: 'No results',
                  subtitle:
                      'No items match "${ctrl.searchQuery.value}" in ${ctrl.activeCaseFilter.value!.label}.',
                  actionLabel: 'Clear filters',
                  onAction: ctrl.clearFilters,
                );
              }
              if (hasCase) {
                return PosUploadEmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'No items in ${ctrl.activeCaseFilter.value!.label}',
                  subtitle:
                      'Try selecting a different case or remove the filter.',
                  actionLabel: 'Show all',
                  onAction: () => ctrl.filterByCase(null),
                );
              }
              return PosUploadEmptyState(
                icon: Icons.search_off,
                title: 'No results',
                subtitle: 'No items match "${ctrl.searchQuery.value}".',
                actionLabel: 'Clear search',
                onAction: () {
                  _searchCtrl.clear();
                  ctrl.filterByText('');
                },
              );
            }

            return RefreshIndicator(
              // Fix #12 — pull-to-refresh
              onRefresh: ctrl.reloadDocument,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  16,
                  4,
                  16,
                  24 + MediaQuery.of(context).padding.bottom,
                ),
                itemCount: items.length + (hidden > 0 ? 2 : 1),
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  if (index == items.length && hidden > 0) {
                    return _NotOnNoteRow(
                      count: hidden,
                      onTap: () => ctrl.filterByNote(NoteLineFilter.notOnNote),
                    );
                  }
                  if (index >= items.length) {
                    return _ItemsEnd(
                      packing: packing == null || packing.hasNoSlips
                          ? null
                          : packing,
                    );
                  }
                  final item = items[index];
                  return Obx(() {
                    final allPsItems = ctrl.resolvedPsItems[item.idx] ?? [];
                    final cf = ctrl.activeCaseFilter.value;
                    final overview =
                        ctrl.packing.value ?? ctrl.lineOverview.value;
                    final line = overview?.lines[item.idx];
                    final fields = ctrl.itemFields.state.value;
                    final layout = ctrl.itemLayout.layout.value;
                    final visiblePsItems = cf == null
                        ? allPsItems
                        : allPsItems
                              .where((e) => e.psName == cf.psName)
                              .toList();
                    return PosUploadItemCard(
                      key: ValueKey(item.idx),
                      item: item,
                      fields: fields,
                      layout: layout,
                      displayIndex: item.idx,
                      isLoadingLinked: ctrl.isLoadingLinked.value,
                      isLoadingPS: ctrl.isLoadingPackingSlips.value,
                      linkedDocType: ctrl.linkedDocType.value,
                      resolvedSerial: ctrl.resolvedSerials[item.idx],
                      progress: overview == null || line == null
                          ? null
                          : LineProgressBars(
                              line: line,
                              overview: overview,
                              noteDocstatus:
                                  ctrl.deliveryNote.value?.docstatus ?? 0,
                              showPacking: ctrl.packing.value != null,
                            ),
                      hasLinkedDoc: ctrl.resolvedSerials.isNotEmpty,
                      psItems: visiblePsItems,
                    );
                  });
                },
              ),
            );
          }),
        ),
      ],
    );
  }
}

/// The lines that are not on the Delivery Note, folded into one row.
class _NotOnNoteRow extends StatelessWidget {
  const _NotOnNoteRow({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      color: cs.surfaceContainerLowest,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Flexible(
                  child: StatusPill(
                    status: 'Not on the Delivery Note',
                    colorStatus: 'Disabled',
                    wrapLabel: true,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$count ${count == 1 ? 'line' : 'lines'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.scheme.textMuted,
                  ),
                ),
                const Spacer(),
                Icon(Icons.chevron_right, size: 18, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "End of list", with the packing totals of all lines when there are any.
class _ItemsEnd extends StatelessWidget {
  const _ItemsEnd({required this.packing});

  final PackingOverview? packing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = context.scheme.textMuted;
    final packing = this.packing;
    const qty = PackingOverview.formatQty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text('End of list', style: text.labelSmall?.copyWith(color: muted)),
          if (packing != null) ...[
            const SizedBox(height: 2),
            Text(
              [
                'DN Qty ${qty(packing.total)}',
                if (packing.slipsRead) 'Draft Packed Qty ${qty(packing.draft)}',
                'Packed Qty ${qty(packing.packed)}',
                if (packing.slipsRead) packing.casesCount,
              ].join(' · '),
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
