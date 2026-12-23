import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/filter_focus.dart';
import 'package:multimax/app/modules/global_widgets/link_search_sheet.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_item_rate_controller.dart';
import 'package:multimax/app/modules/selling/reports/pos_dn_item_rate/pos_dn_linked_filters.dart';

/// Opens the POS & DN Item Rate filter editor as a scrollable bottom sheet.
/// Reads/writes the controller's reactive filter state; multi-select link
/// filters render as removable chips fed by a searchable picker.
/// [focusKey] (an `activeFilters` key) opens the sheet on that filter, ready
/// to edit: a link list opens its picker, a date its date picker, a switch
/// scrolls into view.
void showPosDnItemRateFilterSheet(
    BuildContext context, PosDnItemRateController c, {String? focusKey}) {
  Get.bottomSheet(
    FilterFocusScope.wrap(_PosDnFilterSheet(c: c), focusKey: focusKey),
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
  );
}

class _PosDnFilterSheet extends StatefulWidget {
  final PosDnItemRateController c;
  const _PosDnFilterSheet({required this.c});

  @override
  State<_PosDnFilterSheet> createState() => _PosDnFilterSheetState();
}

class _PosDnFilterSheetState extends State<_PosDnFilterSheet> {
  PosDnItemRateController get c => widget.c;

  Future<void> _pickLink({
    required String doctype,
    required String title,
    required ValueChanged<String> onSelected,
  }) async {
    await Get.bottomSheet(
      LinkSearchSheet(
        title: title,
        onSearch: (q) =>
            Get.find<ApiProvider>().searchLinkOptions(doctype, query: q),
        onSelected: onSelected,
      ),
      isScrollControlled: true,
    );
  }

  Future<void> _pickDate(RxnString target) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(target.value ?? '') ?? now,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) {
      target.value = '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
    }
  }

  void _addPosUpload() => _pickLink(
        doctype: 'POS Upload',
        title: 'Select POS Upload',
        onSelected: (v) => c.addTo(c.posUploads, v),
      );

  // ── Linked filters ─────────────────────────────────────────────────────
  // Customer Group ↔ Customer and Item Group ↔ Variant Of: each side limits
  // the other's picker, and a group stands for itself and its sub-groups, as
  // in the report.

  final _trees = <PosDnLinkedFilter, Future<PosDnGroupTree?>>{};

  /// What the last change of groups removed, shown under the list it left.
  final _removedCustomers = <String>[].obs;
  final _removedTemplates = <String>[].obs;

  /// Counts the stale checks of each pair, so a slow one cannot overwrite a
  /// later one.
  final _staleChecks = <PosDnLinkedFilter, int>{};

  RxList<String> _groupsOf(PosDnLinkedFilter pair) =>
      pair == PosDnLinkedFilter.customers ? c.customerGroups : c.itemGroups;
  RxList<String> _membersOf(PosDnLinkedFilter pair) =>
      pair == PosDnLinkedFilter.customers ? c.customers : c.variantOfs;
  RxList<String> _removedOf(PosDnLinkedFilter pair) =>
      pair == PosDnLinkedFilter.customers
          ? _removedCustomers
          : _removedTemplates;

  /// The group tree, read once for the sheet; a failed read is tried again.
  Future<PosDnGroupTree?> _tree(PosDnLinkedFilter pair) {
    final cached = _trees[pair];
    if (cached != null) return cached;
    final read = pair.loadTree(Get.find<ApiProvider>());
    _trees[pair] = read;
    read.then((tree) {
      if (tree == null && identical(_trees[pair], read)) _trees.remove(pair);
    });
    return read;
  }

  /// The chosen groups with their sub-groups, for a member picker's filter.
  Future<List<String>> _matchedGroups(PosDnLinkedFilter pair) async {
    final groups = _groupsOf(pair).toList();
    return PosDnLinkedFilter.matched(groups, await _tree(pair)).toList()
      ..sort();
  }

  /// True while a stale check reads from the server: Run Report waits for it,
  /// so the report never runs with a member that is about to be removed.
  final _checking = false.obs;
  int _runningChecks = 0;

  /// Removes the members that can return no row with the chosen groups, and
  /// says which. Nothing is removed unless both the members' groups and the
  /// group tree were read: without the tree a member of a sub-group, which
  /// the report does match, would look stale.
  Future<void> _dropStale(PosDnLinkedFilter pair) async {
    final check = (_staleChecks[pair] ?? 0) + 1;
    _staleChecks[pair] = check;
    final removed = _removedOf(pair)..clear();
    final members = _membersOf(pair).toList();
    if (_groupsOf(pair).isEmpty || members.isEmpty) return;
    _runningChecks++;
    _checking.value = true;
    try {
      final (groupsOfMembers, tree) = await () async {
        final groupsOfMembers =
            await pair.groupsOf(Get.find<ApiProvider>(), members);
        if (groupsOfMembers.isEmpty) return (groupsOfMembers, null);
        return (groupsOfMembers, await _tree(pair));
      }()
          .timeout(_staleCheckTimeout);
      if (!mounted || _staleChecks[pair] != check || tree == null) return;
      final stale = PosDnLinkedFilter.stale(
        // The lists as they are now: either may have changed meanwhile. A
        // member added since has no entry in the groups read, and is kept.
        members: _membersOf(pair).toList(),
        groups: _groupsOf(pair).toList(),
        groupsOfMembers: groupsOfMembers,
        tree: tree,
      );
      if (stale.isEmpty) return;
      _membersOf(pair).removeWhere(stale.contains);
      removed.assignAll(stale);
    } on TimeoutException {
      debugPrint('Linked filter check timed out: nothing removed');
    } finally {
      if (--_runningChecks == 0) _checking.value = false;
    }
  }

  /// Run Report is held back for a check no longer than this.
  static const _staleCheckTimeout = Duration(seconds: 6);

  void _addMember(PosDnLinkedFilter pair, String value) {
    _removedOf(pair).clear();
    c.addTo(_membersOf(pair), value);
  }

  void _removeMember(PosDnLinkedFilter pair, String value) {
    _removedOf(pair).clear();
    c.removeFrom(_membersOf(pair), value);
  }

  void _removeGroup(PosDnLinkedFilter pair, String value) {
    c.removeFrom(_groupsOf(pair), value);
    _dropStale(pair);
  }

  /// Groups for [pair]. With members chosen, only the groups that hold one of
  /// them (their own groups and the groups above); these are read once for
  /// the picker and searched here. Every group if that read gives nothing.
  Future<void> _addGroup(PosDnLinkedFilter pair, String title) async {
    final members = _membersOf(pair).toList();
    Future<List<String>>? holding;
    await Get.bottomSheet(
      LinkSearchSheet(
        title: title,
        onSearch: (q) async {
          final api = Get.find<ApiProvider>();
          if (members.isEmpty) {
            return api.searchLinkOptions(pair.groupDoctype, query: q);
          }
          final groups = await (holding ??= () async {
            final groupsOfMembers = await pair.groupsOf(api, members);
            if (groupsOfMembers.isEmpty) return const <String>[];
            return PosDnLinkedFilter.groupsHolding(
                groupsOfMembers, await _tree(pair));
          }());
          if (groups.isEmpty) {
            return api.searchLinkOptions(pair.groupDoctype, query: q);
          }
          final needle = q.trim().toLowerCase();
          return [
            for (final g in groups)
              if (needle.isEmpty || g.toLowerCase().contains(needle)) g,
          ];
        },
        onSelected: (v) {
          c.addTo(_groupsOf(pair), v);
          _dropStale(pair);
        },
      ),
      isScrollControlled: true,
    );
  }

  void _addCustomerGroup() =>
      _addGroup(PosDnLinkedFilter.customers, 'Select Customer Group');

  void _addItemGroup() =>
      _addGroup(PosDnLinkedFilter.templates, 'Select Item Group');

  /// Customers, only those in the chosen groups and their sub-groups when any
  /// group is chosen.
  Future<void> _addCustomer() async {
    const pair = PosDnLinkedFilter.customers;
    final narrowed = c.customerGroups.isNotEmpty;
    Future<List<String>>? groups;
    await Get.bottomSheet(
      LinkSearchSheet(
        title: 'Select Customer',
        onSearch: (q) async => Get.find<ApiProvider>().searchLinkOptions(
          'Customer',
          query: q,
          filters: narrowed
              ? {
                  'customer_group': [
                    'in',
                    await (groups ??= _matchedGroups(pair)),
                  ],
                }
              : null,
        ),
        onSelected: (v) => _addMember(pair, v),
      ),
      isScrollControlled: true,
    );
  }

  /// Template items, found by code or by name: the rows show both. With item
  /// groups chosen, only templates in those groups and their sub-groups.
  Future<void> _addVariantOf() async {
    const pair = PosDnLinkedFilter.templates;
    final narrowed = c.itemGroups.isNotEmpty;
    Future<List<String>>? groups;
    final names = <String, String>{};
    await Get.bottomSheet(
      LinkSearchSheet(
        title: 'Select Template Item',
        hintText: 'Search by item code or name',
        onSearch: (q) async {
          try {
            final options =
                await Get.find<ApiProvider>().searchLinkOptionsWithTitle(
              'Item',
              titleField: 'item_name',
              query: q,
              filters: {
                'has_variants': 1,
                if (narrowed)
                  'item_group': [
                    'in',
                    await (groups ??= _matchedGroups(pair)),
                  ],
              },
            );
            for (final option in options) {
              if (option.hasDistinctTitle) names[option.name] = option.title;
            }
            return [for (final option in options) option.name];
          } catch (e) {
            // An empty list, as in the other pickers; the user can retype.
            debugPrint('Template item search failed: $e');
            return const [];
          }
        },
        subtitleOf: (code) => names[code],
        onSelected: (v) => _addMember(pair, v),
      ),
      isScrollControlled: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Filters',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const Spacer(),
              TextButton(
                onPressed: () {
                  c.clearFilters();
                  _removedCustomers.clear();
                  _removedTemplates.clear();
                  setState(() {});
                },
                child: const Text('Clear Filters'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                FilterFocusTarget(
                  filterKey: 'pos_upload',
                  onActivate: _addPosUpload,
                  child: _MultiLinkSection(
                  label: 'POS Uploads',
                  values: c.posUploads,
                  onAdd: _addPosUpload,
                  onRemove: (v) => c.removeFrom(c.posUploads, v),
                )),
                // A group before its members: each narrows the other.
                FilterFocusTarget(
                  filterKey: 'customer_group',
                  onActivate: _addCustomerGroup,
                  child: _MultiLinkSection(
                  label: 'Customer Groups',
                  values: c.customerGroups,
                  narrowedBy: c.customers,
                  narrowedHint: 'Only groups that hold a chosen customer',
                  onAdd: _addCustomerGroup,
                  onRemove: (v) =>
                      _removeGroup(PosDnLinkedFilter.customers, v),
                )),
                FilterFocusTarget(
                  filterKey: 'customer',
                  onActivate: _addCustomer,
                  child: _MultiLinkSection(
                  label: 'Customers',
                  values: c.customers,
                  narrowedBy: c.customerGroups,
                  narrowedHint: 'Only customers in the chosen groups',
                  removed: _removedCustomers,
                  removedHint: 'Removed, not in the chosen groups',
                  onAdd: _addCustomer,
                  onRemove: (v) =>
                      _removeMember(PosDnLinkedFilter.customers, v),
                )),
                // Read in the Obx so the hints follow the Variant Of filter:
                // without it, item groups have nothing to narrow or be
                // narrowed by.
                Obx(() {
                  final linked = c.offersVariantOfFilter;
                  return FilterFocusTarget(
                    filterKey: 'item_group',
                    onActivate: _addItemGroup,
                    child: _MultiLinkSection(
                      label: 'Item Groups',
                      values: c.itemGroups,
                      narrowedBy: linked ? c.variantOfs : null,
                      narrowedHint:
                          'Only groups that hold variants of a chosen template',
                      onAdd: _addItemGroup,
                      onRemove: (v) =>
                          _removeGroup(PosDnLinkedFilter.templates, v),
                    ));
                }),
                Obx(() => !c.offersVariantOfFilter
                    ? const SizedBox.shrink()
                    : FilterFocusTarget(
                        filterKey: 'variant_of',
                        onActivate: _addVariantOf,
                        child: _MultiLinkSection(
                          label: 'Variant Of',
                          addLabel: 'Add template item',
                          values: c.variantOfs,
                          narrowedBy: c.itemGroups,
                          narrowedHint:
                              'Only templates in the chosen item groups',
                          removed: _removedTemplates,
                          removedHint:
                              'Removed, no variants in the chosen item groups',
                          onAdd: _addVariantOf,
                          onRemove: (v) =>
                              _removeMember(PosDnLinkedFilter.templates, v),
                        ))),
                const SizedBox(height: 8),

                // ── Dates ───────────────────────────────────────────────
                FilterFocusTarget(
                  filterKey: 'from_date',
                  onActivate: () => _pickDate(c.fromDate),
                  child: Obx(() => _DateRow(
                      label: 'From Date',
                      value: c.fromDate.value,
                      onTap: () => _pickDate(c.fromDate),
                      onClear: () => c.fromDate.value = null,
                    ))),
                const SizedBox(height: 12),
                FilterFocusTarget(
                  filterKey: 'to_date',
                  onActivate: () => _pickDate(c.toDate),
                  child: Obx(() => _DateRow(
                      label: 'To Date',
                      value: c.toDate.value,
                      onTap: () => _pickDate(c.toDate),
                      onClear: () => c.toDate.value = null,
                    ))),
                const SizedBox(height: 8),

                // ── Switches ────────────────────────────────────────────
                // Each SwitchListTile gets a transparent Material so its ink +
                // background paint above the sheet's colour-painted Container
                // instead of being hidden by it.
                FilterFocusTarget(
                  filterKey: 'show_mapped',
                  child: Obx(() => Material(
                      color: Colors.transparent,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Show already-mapped'),
                        value: c.showMapped.value,
                        onChanged: (v) => c.showMapped.value = v,
                      ),
                    ))),
                FilterFocusTarget(
                  filterKey: 'only_coded',
                  child: Obx(() => Material(
                      color: Colors.transparent,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Only lines with a customer code'),
                        value: c.onlyCoded.value,
                        onChanged: (v) => c.onlyCoded.value = v,
                      ),
                    ))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              // Busy while a change of groups is checked against the server.
              child: AsyncFilledButton(
                busy: _checking,
                icon: const Icon(Icons.play_arrow),
                label: 'Run Report',
                loadingLabel: 'Checking filters…',
                onPressed: () {
                  Navigator.of(context).pop();
                  c.runReport();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Label + removable value chips + an "Add" affordance for one multi-select
/// link filter.
class _MultiLinkSection extends StatelessWidget {
  final String label;

  /// Defaults to "Add" and the label in lower case.
  final String? addLabel;
  final RxList<String> values;

  /// Another filter that limits this one's picker while it has values;
  /// [narrowedHint] says so under the label.
  final RxList<String>? narrowedBy;
  final String? narrowedHint;

  /// Values a change in the other filter just removed from this one;
  /// [removedHint] says why, before their names.
  final RxList<String>? removed;
  final String? removedHint;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;
  const _MultiLinkSection({
    required this.label,
    this.addLabel,
    required this.values,
    this.narrowedBy,
    this.narrowedHint,
    this.removed,
    this.removedHint,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          if (narrowedBy != null && narrowedHint != null)
            Obx(() => narrowedBy!.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(narrowedHint!,
                        style: TextStyle(
                            fontSize: 12, color: context.scheme.textMuted)),
                  )),
          Obx(() => Wrap(
                spacing: 6,
                runSpacing: 4,
                children: values
                    .map((v) => InputChip(
                          label: Text(v),
                          onDeleted: () => onRemove(v),
                        ))
                    .toList(),
              )),
          if (removed != null && removedHint != null)
            Obx(() => removed!.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('$removedHint: ${removed!.join(', ')}',
                        style: TextStyle(
                            fontSize: 12, color: context.warningInk)),
                  )),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: Text(addLabel ?? 'Add ${label.toLowerCase()}'),
              onPressed: onAdd,
            ),
          ),
        ],
      ),
    );
  }
}

/// Read-only date field: tap to pick, clear icon to unset.
class _DateRow extends StatelessWidget {
  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback onClear;
  const _DateRow({
    required this.label,
    required this.value,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: TextEditingController(text: value ?? ''),
      readOnly: true,
      onTap: onTap,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.calendar_today_outlined),
        suffixIcon: (value ?? '').isEmpty
            ? const Icon(Icons.edit_calendar_outlined, size: 18)
            : IconButton(
                icon: const Icon(Icons.clear, size: 18),
                tooltip: 'Clear',
                onPressed: onClear,
              ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }
}
