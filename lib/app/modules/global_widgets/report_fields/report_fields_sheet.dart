import 'dart:async';
import 'dart:math' as math;

// Keep the shared Material API until the app migrates to material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';

import 'report_field.dart';
import 'report_fields_controller.dart';
import 'report_fields_layout.dart';

class ReportFieldsAction extends StatefulWidget {
  const ReportFieldsAction({super.key, required this.controller, this.layout});

  final ReportFieldsController controller;

  /// Given, the sheet also lets the user reorder the fields and set how many
  /// go on a line.
  final ReportFieldsLayoutController? layout;

  @override
  State<ReportFieldsAction> createState() => _ReportFieldsActionState();
}

class _ReportFieldsActionState extends State<ReportFieldsAction> {
  final _focus = FocusNode(debugLabel: 'Report Fields');
  bool _open = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _show() async {
    if (_open) return;
    _open = true;
    try {
      await showReportFieldsSheet(
        context,
        widget.controller,
        layout: widget.layout,
      );
    } finally {
      _open = false;
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        _focus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    focusNode: _focus,
    tooltip: 'Fields',
    icon: const Icon(Icons.view_agenda_outlined),
    onPressed: _show,
  );
}

Future<void> showReportFieldsSheet(
  BuildContext context,
  ReportFieldsController controller, {
  ReportFieldsLayoutController? layout,
}) {
  unawaited(controller.bind());
  layout?.bind();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.scheme.fg,
    builder: (_) => _FieldsSheet(controller: controller, layout: layout),
  );
}

class _FieldsSheet extends StatefulWidget {
  const _FieldsSheet({required this.controller, this.layout});

  final ReportFieldsController controller;
  final ReportFieldsLayoutController? layout;

  @override
  State<_FieldsSheet> createState() => _FieldsSheetState();
}

class _FieldsSheetState extends State<_FieldsSheet> {
  ReportFieldsController get controller => widget.controller;
  ReportFieldsLayoutController? get layout => widget.layout;

  /// The field whose cell settings are open, if any.
  String? _open;

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: .75,
    maxChildSize: .95,
    builder: (context, scroll) => Obx(() {
      final state = controller.state.value;
      final definition = state.definition;
      final theme = Theme.of(context);
      final layout = this.layout;
      final arranged = layout?.layout.value;
      final saveFailed = layout?.saveFailed.value ?? false;
      final settled =
          !(state.binding ||
              (!state.sessionOnly && !state.snapshot.loaded) ||
              state.snapshot.failure == FieldsFailure.load ||
              state.resetting ||
              state.retrying);
      return Scrollbar(
        controller: scroll,
        child: CustomScrollView(
          controller: scroll,
          slivers: [
            _FieldsSheetHeader(
              child: Material(
                color: context.scheme.fg,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        20,
                        0,
                        8,
                        0,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                'Fields',
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                          ),
                          Flexible(
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: !settled
                                  ? null
                                  : () {
                                      unawaited(controller.resetToDefaults());
                                      layout?.reset();
                                    },
                              child: const Text(
                                'Reset to defaults',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ReportFieldsFeedback(
                      controller: controller,
                      showProgress: true,
                    ),
                  ],
                ),
              ),
            ),
            if (layout != null && arranged != null)
              ..._arrangedSlivers(
                context,
                state,
                layout,
                arranged,
                enabled: settled,
                saveFailed: saveFailed,
              )
            else
              SliverPadding(
                padding: EdgeInsets.only(
                  bottom: 16 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                sliver: SliverList.list(
                  children: [
                    if (definition.alwaysShown.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: Text(
                          definition.alwaysShown,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.scheme.textMuted,
                          ),
                        ),
                      ),
                    if (definition.fields.isEmpty && !state.binding)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Run the report to see its fields'),
                      ),
                    for (final section in definition.sections)
                      if (definition.fields.any(
                        (f) => f.section == section.id,
                      )) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                          child: Semantics(
                            header: true,
                            child: Text(
                              section.title,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                        ),
                        for (final field in definition.fields)
                          if (field.section == section.id)
                            _tile(context, field, section, state),
                      ],
                  ],
                ),
              ),
          ],
        ),
      );
    }),
  );

  Widget _sectionTitle(BuildContext context, FieldSection section) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
    child: Semantics(
      header: true,
      child: Text(section.title, style: Theme.of(context).textTheme.titleSmall),
    ),
  );

  /// The list when the fields can be rearranged: the column count, then per
  /// section the locked fields followed by the movable ones in their order.
  List<Widget> _arrangedSlivers(
    BuildContext context,
    FieldsState state,
    ReportFieldsLayoutController layout,
    FieldsLayout arranged, {
    required bool enabled,
    required bool saveFailed,
  }) {
    final definition = state.definition;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return [
      SliverList.list(
        children: [
          if (saveFailed)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'Could not save the layout',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: dark ? AppColors.red300 : AppColors.red700,
                  ),
                ),
              ),
            ),
          if (definition.alwaysShown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                definition.alwaysShown,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.scheme.textMuted,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Semantics(
              header: true,
              child: Text('Columns', style: theme.textTheme.titleSmall),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SegmentedButton<int>(
                  key: const ValueKey('fields-columns'),
                  showSelectedIcon: false,
                  segments: [
                    for (final count in layout.columnChoices)
                      ButtonSegment(
                        value: count,
                        label: Text(count == 0 ? 'Auto' : '$count'),
                        tooltip: count == 0
                            ? 'As many fields on a line as fit'
                            : null,
                      ),
                  ],
                  selected: {arranged.columns},
                  onSelectionChanged: enabled
                      ? (picked) => layout.setColumns(picked.first)
                      : null,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              'Drag a handle to change the order. The sliders icon opens a '
              'field\'s nested fields, direction, width and condition.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.scheme.textMuted,
              ),
            ),
          ),
        ],
      ),
      for (final section in definition.sections)
        if (definition.fields.any((f) => f.section == section.id)) ...[
          SliverList.list(
            children: [
              _sectionTitle(context, section),
              for (final field in definition.fields)
                if (field.section == section.id && field.locked)
                  _withSettings(
                    context,
                    state,
                    layout,
                    arranged,
                    field,
                    section,
                    enabled: enabled,
                  ),
            ],
          ),
          _movable(context, state, layout, arranged, section, enabled),
        ],
      SliverToBoxAdapter(
        child: SizedBox(height: 16 + MediaQuery.viewPaddingOf(context).bottom),
      ),
    ];
  }

  Widget _movable(
    BuildContext context,
    FieldsState state,
    ReportFieldsLayoutController layout,
    FieldsLayout arranged,
    FieldSection section,
    bool enabled,
  ) {
    // The saved order covers every section; a move rewrites it whole.
    final all = orderFields([
      for (final field in state.definition.fields)
        if (!field.locked) field.key,
    ], arranged);
    final keys = [
      for (final key in all)
        if (state.definition.field(key)?.section == section.id) key,
    ];
    // [to] counts as in `ReorderableListView.onReorder`: before removal.
    void move(int from, int to) {
      if (from < 0 || from >= keys.length || to < 0 || to > keys.length) {
        return;
      }
      final moved = [...keys];
      final key = moved.removeAt(from);
      moved.insert(to > from ? to - 1 : to, key);
      // Refill this section's slots in the full order with the new sequence.
      var next = 0;
      final full = [
        for (final key in all) keys.contains(key) ? moved[next++] : key,
      ];
      layout.setOrder(full);
    }

    return SliverReorderableList(
      itemCount: keys.length,
      onReorder: move,
      proxyDecorator: (child, _, _) =>
          Material(color: context.scheme.fg, elevation: 4, child: child),
      itemBuilder: (context, index) {
        final field = state.definition.field(keys[index])!;
        final label = field.column.label;
        final icon = SizedBox.square(
          dimension: 48,
          child: Icon(
            Icons.drag_handle,
            color: enabled
                ? context.scheme.textMuted
                : context.scheme.textSubtle,
          ),
        );
        return _withSettings(
          context,
          state,
          layout,
          arranged,
          field,
          section,
          enabled: enabled,
          handle: !enabled
              ? ExcludeSemantics(child: icon)
              : Semantics(
                  key: ValueKey(('handle', field.key)),
                  label: 'Reorder $label',
                  customSemanticsActions: {
                    if (index > 0)
                      const CustomSemanticsAction(label: 'Move up'): () =>
                          move(index, index - 1),
                    if (index < keys.length - 1)
                      const CustomSemanticsAction(label: 'Move down'): () =>
                          move(index, index + 2),
                  },
                  child: ReorderableDragStartListener(
                    index: index,
                    child: icon,
                  ),
                ),
        );
      },
    );
  }

  /// The field's tile with the button that opens its cell settings, and
  /// those settings under it while they are open.
  Widget _withSettings(
    BuildContext context,
    FieldsState state,
    ReportFieldsLayoutController layout,
    FieldsLayout arranged,
    ReportField field,
    FieldSection section, {
    required bool enabled,
    Widget? handle,
  }) {
    final open = _open == field.key;
    final cell = cellOf(arranged, field.key);
    final label = field.column.label;
    return Column(
      key: ValueKey(('item', field.key)),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tile(
          context,
          field,
          section,
          state,
          handle: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: ValueKey(('settings', field.key)),
                tooltip: open ? 'Close $label settings' : '$label settings',
                // Set here: a locked field's tile would grey the button out,
                // though it still opens the settings.
                color: context.scheme.textMuted,
                isSelected: open,
                icon: Badge(
                  isLabelVisible: !cell.isDefault,
                  smallSize: 8,
                  child: const Icon(Icons.tune),
                ),
                onPressed: () =>
                    setState(() => _open = open ? null : field.key),
              ),
              ?handle,
            ],
          ),
        ),
        if (open)
          _CellSettings(
            definition: state.definition,
            field: field,
            cell: cell,
            enabled: enabled,
            onChanged: (next) => layout.setCell(field.key, next),
          ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    ReportField field,
    FieldSection section,
    FieldsState state, {
    Widget? handle,
  }) {
    final prerequisite = field.requiresKey;
    final prerequisiteLabel = prerequisite == null
        ? null
        : state.label(prerequisite);
    final details = [
      if (field.hint case final hint?) hint,
      if (field.locked) 'Always shown',
      if (prerequisite != null &&
          prerequisiteLabel != null &&
          !state.shows(prerequisite))
        'Requires $prerequisiteLabel',
      if (state.pendingKeys.contains(field.key)) 'Saving…',
    ];
    final editable = controller.canEdit(field.key);
    final pending = state.pendingKeys.contains(field.key);
    void toggle(bool visible) =>
        unawaited(controller.setVisible(field.key, visible));
    return _FieldFocus(
      key: ValueKey(('field', field.key)),
      canFocus: editable || pending,
      activate: editable ? () => toggle(!state.selected(field.key)) : null,
      builder: (context, focused) => CheckboxListTile(
        key: ValueKey(field.key),
        minTileHeight: 48,
        tileColor: focused ? Theme.of(context).focusColor : null,
        controlAffinity: ListTileControlAffinity.leading,
        secondary: handle,
        title: Semantics(
          label: '${section.title}, ${field.column.label}',
          excludeSemantics: true,
          child: Text(field.column.label),
        ),
        subtitle: details.isEmpty
            ? null
            : Text(
                details.join(' · '),
                style: TextStyle(color: context.scheme.textMuted),
              ),
        value: state.selected(field.key),
        onChanged: editable
            ? (checked) {
                if (checked != null) toggle(checked);
              }
            : null,
      ),
    );
  }
}

/// One field's cell settings, after the Print Format Builder's column
/// panel: the fields nested in the cell, their direction, the cell's width
/// and the condition for showing it.
class _CellSettings extends StatelessWidget {
  const _CellSettings({
    required this.definition,
    required this.field,
    required this.cell,
    required this.enabled,
    required this.onChanged,
  });

  final ReportFieldsDefinition definition;
  final ReportField field;
  final FieldCell cell;
  final bool enabled;
  final ValueChanged<FieldCell> onChanged;

  String _label(String key) => definition.field(key)?.column.label ?? key;

  void _move(int from, int to) {
    final nested = [...cell.nested];
    if (from < 0 || from >= nested.length || to < 0 || to > nested.length) {
      return;
    }
    final moved = nested.removeAt(from);
    nested.insert(to > from ? to - 1 : to, moved);
    onChanged(cell.copyWith(nested: nested));
  }

  void _replace(int index, NestedField next) => onChanged(
    cell.copyWith(
      nested: [
        for (final (at, nested) in cell.nested.indexed)
          at == index ? next : nested,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = context.scheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.textMuted);
    final name = field.column.label;
    // A stored key the definition no longer has stays stored but is not shown.
    final nested = [
      for (final (index, entry) in cell.nested.indexed)
        if (definition.field(entry.key) != null) (index: index, entry: entry),
    ];
    final addable = [
      for (final other in definition.fields)
        if (other.key != field.key &&
            !cell.nested.any((entry) => entry.key == other.key))
          other,
    ];
    Widget setting(String title, Widget child) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(width: 92, child: Text(title, style: muted)),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: child,
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 16, 12),
      child: Semantics(
        container: true,
        label: '$name settings',
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.subtle,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.border),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 4, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Nested fields', style: theme.textTheme.labelLarge),
                if (nested.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'None. A nested field shows inside $name.',
                      style: muted,
                    ),
                  )
                else
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: nested.length,
                    onReorder: (from, to) => _move(
                      nested[from].index,
                      to >= nested.length
                          ? cell.nested.length
                          : nested[to].index,
                    ),
                    proxyDecorator: (child, _, _) =>
                        Material(color: scheme.fg, elevation: 4, child: child),
                    itemBuilder: (context, at) {
                      final (:index, :entry) = nested[at];
                      final label = _label(entry.key);
                      final grip = SizedBox.square(
                        dimension: 40,
                        child: Icon(
                          Icons.drag_indicator,
                          size: 20,
                          color: enabled ? scheme.textMuted : scheme.textSubtle,
                        ),
                      );
                      return Row(
                        key: ValueKey(('nested', field.key, entry.key)),
                        children: [
                          if (!enabled)
                            ExcludeSemantics(child: grip)
                          else
                            Semantics(
                              key: ValueKey((
                                'nested-handle',
                                field.key,
                                entry.key,
                              )),
                              label: 'Reorder $label in $name',
                              customSemanticsActions: {
                                if (at > 0)
                                  const CustomSemanticsAction(
                                    label: 'Move up',
                                  ): () =>
                                      _move(index, nested[at - 1].index),
                                if (at < nested.length - 1)
                                  const CustomSemanticsAction(
                                    label: 'Move down',
                                  ): () =>
                                      _move(index, nested[at + 1].index + 1),
                              },
                              child: ReorderableDragStartListener(
                                index: at,
                                child: grip,
                              ),
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(label, style: theme.textTheme.bodyMedium),
                                DropdownButton<NestedStyle>(
                                  key: ValueKey((
                                    'nested-style',
                                    field.key,
                                    entry.key,
                                  )),
                                  value: entry.style,
                                  isDense: true,
                                  underline: const SizedBox.shrink(),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.textMuted,
                                  ),
                                  items: [
                                    for (final style in NestedStyle.values)
                                      DropdownMenuItem(
                                        value: style,
                                        child: Text(style.title),
                                      ),
                                  ],
                                  onChanged: !enabled
                                      ? null
                                      : (style) {
                                          if (style == null) return;
                                          _replace(index, (
                                            key: entry.key,
                                            style: style,
                                            label: entry.label,
                                          ));
                                        },
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: ValueKey((
                              'nested-label',
                              field.key,
                              entry.key,
                            )),
                            tooltip: entry.label
                                ? 'Hide the $label label'
                                : 'Show the $label label',
                            isSelected: entry.label,
                            color: scheme.textMuted,
                            icon: const Icon(Icons.label_off_outlined),
                            selectedIcon: const Icon(Icons.label),
                            onPressed: !enabled
                                ? null
                                : () => _replace(index, (
                                    key: entry.key,
                                    style: entry.style,
                                    label: !entry.label,
                                  )),
                          ),
                          IconButton(
                            key: ValueKey((
                              'nested-remove',
                              field.key,
                              entry.key,
                            )),
                            tooltip: 'Remove $label from $name',
                            color: scheme.textMuted,
                            icon: const Icon(Icons.close),
                            onPressed: !enabled
                                ? null
                                : () => onChanged(
                                    cell.copyWith(
                                      nested: [
                                        for (final (at, nested)
                                            in cell.nested.indexed)
                                          if (at != index) nested,
                                      ],
                                    ),
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: MenuAnchor(
                    menuChildren: [
                      for (final other in addable)
                        MenuItemButton(
                          key: ValueKey(('nest', field.key, other.key)),
                          onPressed: () => onChanged(
                            cell.copyWith(
                              nested: [
                                ...cell.nested,
                                (
                                  key: other.key,
                                  style: NestedStyle.secondary,
                                  label: false,
                                ),
                              ],
                            ),
                          ),
                          child: Text(other.column.label),
                        ),
                    ],
                    builder: (context, menu, _) => TextButton.icon(
                      key: ValueKey(('add-nested', field.key)),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Add field'),
                      onPressed: !enabled || addable.isEmpty
                          ? null
                          : () => menu.isOpen ? menu.close() : menu.open(),
                    ),
                  ),
                ),
                setting(
                  'Direction',
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SegmentedButton<bool>(
                      key: ValueKey(('direction', field.key)),
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('Vertical')),
                        ButtonSegment(value: true, label: Text('Horizontal')),
                      ],
                      selected: {cell.horizontal},
                      onSelectionChanged: enabled
                          ? (picked) => onChanged(
                              cell.copyWith(horizontal: picked.first),
                            )
                          : null,
                    ),
                  ),
                ),
                // A locked field is the title: it has the full line and
                // always shows.
                if (!field.locked) ...[
                  setting(
                    'Width',
                    DropdownButton<int>(
                      key: ValueKey(('width', field.key)),
                      value: cell.width,
                      items: [
                        for (final width in FieldCell.widths)
                          DropdownMenuItem(
                            value: width,
                            child: Text(width == 0 ? 'Auto' : '$width%'),
                          ),
                      ],
                      onChanged: !enabled
                          ? null
                          : (width) {
                              if (width != null) {
                                onChanged(cell.copyWith(width: width));
                              }
                            },
                    ),
                  ),
                  setting(
                    'Show when',
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: DropdownButton<String>(
                        key: ValueKey(('show-when', field.key)),
                        isExpanded: true,
                        value: definition.field(cell.showWhen ?? '') == null
                            ? ''
                            : cell.showWhen,
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Always'),
                          ),
                          for (final other in definition.fields)
                            DropdownMenuItem(
                              value: other.key,
                              child: Text(
                                '${other.column.label} has a value',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: !enabled
                            ? null
                            : (key) => onChanged(
                                cell.withShowWhen(
                                  key == null || key.isEmpty ? null : key,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldFocus extends StatefulWidget {
  const _FieldFocus({
    super.key,
    required this.canFocus,
    required this.activate,
    required this.builder,
  });

  final bool canFocus;
  final VoidCallback? activate;
  final Widget Function(BuildContext context, bool focused) builder;

  @override
  State<_FieldFocus> createState() => _FieldFocusState();
}

class _FieldFocusState extends State<_FieldFocus> {
  bool _highlight = false;

  Object? _activate(Intent intent) {
    widget.activate?.call();
    return null;
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    enabled: widget.canFocus,
    descendantsAreFocusable: false,
    onShowFocusHighlight: (visible) {
      if (mounted) setState(() => _highlight = visible);
    },
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: _activate),
      ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
        onInvoke: _activate,
      ),
    },
    child: widget.builder(context, _highlight),
  );
}

class _FieldsSheetHeader extends SingleChildRenderObjectWidget {
  const _FieldsSheetHeader({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFieldsSheetHeader();
}

/// Pins the measured controls when there is room for a field below them.
/// In a short extent the same controls scroll with the list.
class _RenderFieldsSheetHeader extends RenderSliverToBoxAdapter {
  bool _pinned = false;

  @override
  void performLayout() {
    super.performLayout();
    final box = child;
    final extent = geometry!.scrollExtent;
    _pinned = box != null && extent + 48 <= constraints.viewportMainAxisExtent;
    if (!_pinned) return;

    final available = constraints.remainingPaintExtent;
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: math.min(extent, available),
      layoutExtent: (extent - constraints.scrollOffset).clamp(0.0, available),
      maxPaintExtent: extent,
      maxScrollObstructionExtent: extent,
      cacheExtent: geometry!.cacheExtent,
      hasVisualOverflow: true,
    );
    final parentData = box!.parentData! as SliverPhysicalParentData;
    parentData.paintOffset = Offset.zero;
  }

  @override
  double childMainAxisPosition(RenderBox child) =>
      _pinned ? 0 : super.childMainAxisPosition(child);

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    if (_pinned && constraints.scrollOffset > 0) {
      config.addTagForChildren(RenderViewport.excludeFromScrolling);
    }
  }
}

class ReportFieldsFeedback extends StatelessWidget {
  const ReportFieldsFeedback({
    super.key,
    required this.controller,
    this.showProgress = false,
    this.atBottom = false,
  });

  final ReportFieldsController controller;
  final bool showProgress;
  final bool atBottom;

  @override
  Widget build(BuildContext context) => Obx(() {
    final state = controller.state.value;
    final snapshot = state.snapshot;
    final busy =
        state.binding ||
        state.resetting ||
        state.retrying ||
        state.pendingKeys.isNotEmpty ||
        snapshot.saving;
    final failure = snapshot.failure;
    final message = switch (failure) {
      FieldsFailure.load => 'Could not load field settings',
      FieldsFailure.save => 'Could not save field settings',
      null when !showProgress && ModalRoute.isCurrentOf(context) == false =>
        null,
      null when state.binding => 'Loading field settings…',
      null when busy => 'Saving field settings…',
      null when showProgress && state.sessionOnly =>
        'Field settings apply to this session',
      null => null,
    };
    if (message == null) return const SizedBox.shrink();
    final scheme = context.scheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final errorInk = dark ? AppColors.red300 : AppColors.red700;
    final body = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 12, 4),
      child: Row(
        children: [
          if (busy) ...[
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
          ] else if (failure != null) ...[
            Icon(Icons.error_outline, size: 18, color: errorInk),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: failure == null ? scheme.textMuted : errorInk,
                ),
              ),
            ),
          ),
          if (failure != null)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: busy ? null : () => unawaited(controller.retry()),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
    if (!atBottom) return body;
    return Material(
      color: scheme.fg,
      elevation: 2,
      child: SafeArea(top: false, child: body),
    );
  });
}
