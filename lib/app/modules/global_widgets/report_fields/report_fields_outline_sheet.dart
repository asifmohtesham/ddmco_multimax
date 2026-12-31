import 'dart:async';

// Keep the shared Material API until the app migrates to material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';

import 'fields_outline.dart';
import 'report_field.dart';
import 'report_fields_controller.dart';
import 'report_fields_layout.dart';
import 'report_fields_sheet.dart';

/// Draws an example of the card as [outline] says.
typedef FieldsPreview =
    Widget Function(BuildContext context, FieldsOutline outline, int columns);

/// The Fields sheet of a card whose fields can be arranged. The list has the
/// shape of the card: a field inside another one is indented under it. A tick
/// shows a field, a drag up or down moves it, sideways puts it inside or
/// takes it out, and a tap on its name opens the rest of its settings.
class FieldsOutlineSheet extends StatefulWidget {
  const FieldsOutlineSheet({
    super.key,
    required this.controller,
    required this.layout,
    required this.preview,
  });

  final ReportFieldsController controller;
  final ReportFieldsLayoutController layout;
  final FieldsPreview preview;

  @override
  State<FieldsOutlineSheet> createState() => _FieldsOutlineSheetState();
}

class _FieldsOutlineSheetState extends State<FieldsOutlineSheet> {
  ReportFieldsController get controller => widget.controller;
  ReportFieldsLayoutController get layout => widget.layout;

  /// The field whose settings are open, if any.
  String? _open;

  /// How far sideways a drag has to go to nest a field or take it out.
  static const _indent = 24.0;

  final _rows = <String, GlobalKey>{};
  final _header = GlobalKey();

  /// What is being dragged, from where, and how the list is until it is let
  /// go; saved only then.
  ({String key, int pointer, double x, int depth})? _drag;
  FieldsOutline? _draft;
  Offset _finger = Offset.zero;
  EdgeDraggingAutoScroller? _scroller;

  FieldsOutline get _outline =>
      FieldsOutline.of(controller.state.value, layout.layout.value);

  void _save(FieldsOutline next) {
    layout.setLayout(next.toLayout(layout.layout.value.columns));
    // The ticks of the fields on their own are kept with the controller.
    for (final field in next.fields) {
      if (!field.field.locked && controller.shows(field.key) != field.shown) {
        unawaited(controller.setVisible(field.key, field.shown));
      }
    }
  }

  void _change(String key, PlacedField Function(PlacedField field) change) =>
      _save(_outline.update(key, change));

  void _show(String key, bool shown) =>
      _change(key, (field) => field.copyWith(shown: shown));

  void _reset() {
    unawaited(controller.resetToDefaults());
    layout.reset();
  }

  void _openSettings(String? key, ScrollController scroll) {
    setState(() => _open = key);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void _grab(
    BuildContext context,
    PointerDownEvent event,
    PlacedField field,
    int depth,
  ) {
    if (_drag != null) return;
    _finger = event.position;
    _scroller = EdgeDraggingAutoScroller(
      Scrollable.of(context),
      onScrollViewScrolled: _place,
      velocityScalar: 40,
    );
    setState(() {
      _drag = (
        key: field.key,
        pointer: event.pointer,
        x: event.position.dx,
        depth: depth,
      );
      _draft = _outline;
    });
  }

  void _dragged(PointerMoveEvent event) {
    if (event.pointer != _drag?.pointer) return;
    _finger = event.position;
    _place();
  }

  /// Puts the dragged field where the finger is.
  void _place() {
    final drag = _drag;
    final draft = _draft;
    if (!mounted || drag == null || draft == null) return;
    // Rows whose middle is above the finger, without those that move along.
    final moving = draft.find(drag.key)!;
    final along = {drag.key, for (final kid in moving.kids) kid.key};
    var above = 0;
    for (final row in draft.rows) {
      if (along.contains(row.field.key)) continue;
      final box =
          _rows[row.field.key]?.currentContext?.findRenderObject()
              as RenderBox?;
      if (box == null || !box.attached) continue;
      if (box.localToGlobal(box.size.center(Offset.zero)).dy < _finger.dy) {
        above++;
      }
    }
    final dx = _finger.dx - drag.x;
    final side = Directionality.of(context) == TextDirection.rtl ? -dx : dx;
    final depth = side > _indent
        ? 1
        : side < -_indent
        ? 0
        : drag.depth;
    final next = draft.drop(drag.key, above, depth);
    if (_shape(next) != _shape(draft)) setState(() => _draft = next);
    // The controls over the list count as its edge.
    final header = _header.currentContext?.findRenderObject() as RenderBox?;
    final top = header == null || !header.attached
        ? 0.0
        : (header.localToGlobal(Offset(0, header.size.height)).dy).clamp(
            0.0,
            double.infinity,
          );
    final sheet = Scrollable.maybeOf(
      _rows[drag.key]?.currentContext ?? context,
    )?.context.findRenderObject();
    final sheetTop = sheet is RenderBox
        ? sheet.localToGlobal(Offset.zero).dy
        : 0.0;
    final covered = (top - sheetTop).clamp(0.0, double.infinity);
    _scroller?.startAutoScrollIfNecessary(
      Rect.fromLTRB(
        _finger.dx,
        _finger.dy - covered - 16,
        _finger.dx + 1,
        // Before the finger is on Android's navigation bar.
        _finger.dy + 24 + MediaQuery.viewPaddingOf(context).bottom,
      ),
    );
  }

  static String _shape(FieldsOutline outline) =>
      outline.rows.map((row) => '${row.depth}${row.field.key}').join(' ');

  void _letGo(PointerEvent event) {
    if (event.pointer != _drag?.pointer) return;
    _scroller?.stopAutoScroll();
    final next = _draft!;
    // One that was interrupted, by a call for instance, leaves all as it was.
    final moved = event is PointerUpEvent && _shape(next) != _shape(_outline);
    setState(() {
      _drag = null;
      _draft = null;
      _scroller = null;
    });
    if (moved) _save(next);
  }

  @override
  void dispose() {
    _scroller?.stopAutoScroll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _open == null,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) setState(() => _open = null);
    },
    child: DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      maxChildSize: .95,
      builder: (context, scroll) => Obx(() {
        final state = controller.state.value;
        final arranged = layout.layout.value;
        final outline = _draft ?? FieldsOutline.of(state, arranged);
        final open = outline.find(_open ?? '');
        final scheme = context.scheme;
        return Scrollbar(
          controller: scroll,
          child: CustomScrollView(
            controller: scroll,
            slivers: [
              FieldsSheetHeader(
                roomBelow: 260,
                child: Material(
                  key: _header,
                  color: scheme.fg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (open == null)
                        ..._head(context, state, outline)
                      else
                        _settingsHead(context, open, scroll),
                      ReportFieldsFeedback(
                        controller: controller,
                        showProgress: true,
                      ),
                      if (layout.saveFailed.value) const _SaveFailed(),
                      _Example(
                        child: widget.preview(
                          context,
                          outline,
                          arranged.columns,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: 16 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  child: open == null
                      ? _list(context, state, outline, arranged, scroll)
                      : _FieldSettings(
                          outline: outline,
                          field: open,
                          enabled:
                              state.settled &&
                              !state.pendingKeys.contains(open.key),
                          hasWidth: layout.columnChoices.isNotEmpty,
                          onChanged: _save,
                        ),
                ),
              ),
            ],
          ),
        );
      }),
    ),
  );

  List<Widget> _head(
    BuildContext context,
    FieldsState state,
    FieldsOutline outline,
  ) {
    final text = Theme.of(context).textTheme;
    return [
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Fields', style: text.titleLarge),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: state.settled ? _reset : null,
              child: const Text('Reset'),
            ),
          ],
        ),
      ),
      _SwitchRow(
        key: const ValueKey('field-labels'),
        title: 'Show labels',
        value: outline.labelled,
        onChanged: state.settled
            ? (on) => _save(
                outline.withLabels(
                  on,
                  FieldsOutline.of(state, layout.defaults),
                ),
              )
            : null,
      ),
    ];
  }

  Widget _settingsHead(
    BuildContext context,
    PlacedField field,
    ScrollController scroll,
  ) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, end: 20, bottom: 4),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Back to Fields',
          // The app's own colour for these is for the header.
          color: context.scheme.text,
          icon: const Icon(Icons.arrow_back),
          onPressed: () => _openSettings(null, scroll),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  field.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (field.field.hint case final hint?)
                Text(hint, style: _muted(context)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _list(
    BuildContext context,
    FieldsState state,
    FieldsOutline outline,
    FieldsLayout arranged,
    ScrollController scroll,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (layout.columnChoices.isNotEmpty)
        _Setting(
          'Columns',
          SegmentedButton<int>(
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
            onSelectionChanged: state.settled
                ? (picked) => layout.setColumns(picked.first)
                : null,
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
        child: Text(
          [
            'Tap a name for its settings. Drag up or down to reorder, '
                'sideways to nest.',
            if (state.definition.alwaysShown.isNotEmpty)
              state.definition.alwaysShown,
          ].join(' '),
          style: _muted(context),
        ),
      ),
      // Flat, so that a row keeps its state, and the finger, wherever it goes.
      for (final row in outline.rows)
        _row(context, state, outline, row.field, row.depth, scroll),
    ],
  );

  Widget _row(
    BuildContext context,
    FieldsState state,
    FieldsOutline outline,
    PlacedField field,
    int depth,
    ScrollController scroll,
  ) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final key = field.key;
    final enabled = state.settled && !state.pendingKeys.contains(key);
    final held = _drag?.key == key;
    final details = [
      if (field.field.hint case final hint?) hint,
      if (field.field.locked) 'Always shown',
    ];
    final siblings = outline.siblingsOf(key);
    final at = siblings.indexOf(key);
    // A drag that starts at the edge of the screen is Android's Back.
    final edges = MediaQuery.systemGestureInsetsOf(context);
    final edge = Directionality.of(context) == TextDirection.rtl
        ? edges.left
        : edges.right;
    return Material(
      key: _rows.putIfAbsent(key, GlobalKey.new),
      color: held
          ? Color.alphaBlend(scheme.primary.withValues(alpha: .1), scheme.fg)
          : scheme.fg,
      child: IntrinsicHeight(
        child: Row(
          children: [
            if (depth > 0) ...[
              const SizedBox(width: 31),
              VerticalDivider(
                width: 2,
                thickness: 2,
                color: scheme.borderStrong,
              ),
              const SizedBox(width: 7),
            ] else
              const SizedBox(width: 8),
            SizedBox.square(
              dimension: 48,
              child: field.field.locked
                  ? Icon(Icons.lock_outline, size: 18, color: scheme.textMuted)
                  : Checkbox(
                      key: ValueKey(('show', key)),
                      semanticLabel: 'Show ${field.name}',
                      value: field.shown,
                      onChanged: enabled
                          ? (shown) => _show(key, shown ?? false)
                          : null,
                    ),
            ),
            Expanded(
              child: Semantics(
                button: true,
                hint: 'Settings',
                child: InkWell(
                  key: ValueKey(('settings', key)),
                  onTap: () => _openSettings(key, scroll),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: AlignmentDirectional.centerStart,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          field.name,
                          style: text.bodyLarge?.copyWith(
                            color: field.shown ? scheme.text : scheme.textMuted,
                          ),
                        ),
                        if (details.isNotEmpty)
                          Text(details.join(' · '), style: _muted(context)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (field.field.fixed)
              const SizedBox(width: 56)
            else
              Builder(
                builder: (context) => Semantics(
                  key: ValueKey(('handle', key)),
                  label: 'Move ${field.name}',
                  customSemanticsActions: {
                    if (enabled && at > 0)
                      const CustomSemanticsAction(label: 'Move up'): () =>
                          _save(outline.step(key, -1)),
                    if (enabled && at < siblings.length - 1)
                      const CustomSemanticsAction(label: 'Move down'): () =>
                          _save(outline.step(key, 1)),
                  },
                  child: Listener(
                    onPointerDown: enabled
                        ? (event) => _grab(context, event, field, depth)
                        : null,
                    onPointerMove: _dragged,
                    onPointerUp: _letGo,
                    onPointerCancel: _letGo,
                    // Takes the finger from the list and the sheet at once.
                    child: RawGestureDetector(
                      behavior: HitTestBehavior.opaque,
                      gestures: {
                        if (enabled)
                          EagerGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                EagerGestureRecognizer
                              >(EagerGestureRecognizer.new, (_) {}),
                      },
                      child: SizedBox(
                        width: 56,
                        height: 48,
                        child: Icon(
                          Icons.drag_indicator,
                          color: enabled ? scheme.textMuted : scheme.textSubtle,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(width: edge),
          ],
        ),
      ),
    );
  }
}

TextStyle? _muted(BuildContext context) => Theme.of(
  context,
).textTheme.bodySmall?.copyWith(color: context.scheme.textMuted);

class _SaveFailed extends StatelessWidget {
  const _SaveFailed();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    child: Semantics(
      liveRegion: true,
      child: Text(
        'Could not save the layout',
        style: _muted(context)?.copyWith(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.red300
              : AppColors.red700,
        ),
      ),
    ),
  );
}

/// The example card. It is only to look at.
class _Example extends StatelessWidget {
  const _Example({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
    child: Semantics(
      container: true,
      label: 'Example',
      child: IgnorePointer(
        child: ExcludeFocus(
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: context.scheme.border),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: const EdgeInsetsDirectional.only(start: 20, end: 12),
    minTileHeight: 48,
    title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
    value: value,
    onChanged: onChanged,
  );
}

/// [title] with its control beside it, or below when there is no room.
class _Setting extends StatelessWidget {
  const _Setting(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 12, 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        children: [
          Text(title, style: Theme.of(context).textTheme.bodyLarge),
          FittedBox(fit: BoxFit.scaleDown, child: child),
        ],
      ),
    ),
  );
}

/// The settings of one field, the same for a field on its own and one inside
/// another.
class _FieldSettings extends StatelessWidget {
  const _FieldSettings({
    required this.outline,
    required this.field,
    required this.enabled,
    required this.hasWidth,
    required this.onChanged,
  });

  final FieldsOutline outline;
  final PlacedField field;
  final bool enabled;
  final bool hasWidth;
  final ValueChanged<FieldsOutline> onChanged;

  @override
  Widget build(BuildContext context) {
    final key = field.key;
    final parent = outline.parentOf(key);
    final siblings = outline.siblingsOf(key);
    final at = siblings.indexOf(key);
    void change(PlacedField Function(PlacedField field) change) =>
        onChanged(outline.update(key, change));
    final condition = outline.find(field.showWhen ?? '')?.name;
    final rows = [
      if (field.field.locked)
        _Setting('Show', Text('Always shown', style: _muted(context)))
      else
        _SwitchRow(
          key: ValueKey(('set-show', key)),
          title: 'Show',
          value: field.shown,
          onChanged: enabled
              ? (on) => change((field) => field.copyWith(shown: on))
              : null,
        ),
      if (!field.field.image) ...[
        _SwitchRow(
          key: ValueKey(('set-label', key)),
          title: 'Label',
          value: field.label,
          onChanged: enabled && field.shown
              ? (on) => change((field) => field.copyWith(label: on))
              : null,
        ),
        _Setting(
          'Text',
          SegmentedButton<NestedStyle>(
            key: ValueKey(('set-style', key)),
            showSelectedIcon: false,
            segments: [
              for (final style in NestedStyle.values)
                ButtonSegment(value: style, label: Text(style.title)),
            ],
            selected: {field.style},
            onSelectionChanged: enabled
                ? (picked) =>
                      change((field) => field.copyWith(style: picked.first))
                : null,
          ),
        ),
      ],
      if (field.canNest)
        _Setting(
          'Place',
          DropdownButton<String>(
            key: ValueKey(('set-place', key)),
            value: parent?.key ?? '',
            items: [
              const DropdownMenuItem(value: '', child: Text('On its own')),
              for (final other in outline.fields)
                if (other.key != key && other.canHold)
                  DropdownMenuItem(
                    value: other.key,
                    child: Text('Inside ${other.name}'),
                  ),
            ],
            onChanged: enabled
                ? (picked) => onChanged(
                    outline.putInside(
                      key,
                      picked == null || picked.isEmpty ? null : picked,
                    ),
                  )
                : null,
          ),
        ),
      if (field.kids.isNotEmpty)
        _Setting(
          'Fields inside',
          SegmentedButton<bool>(
            key: ValueKey(('set-beside', key)),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Below')),
              ButtonSegment(value: true, label: Text('Beside')),
            ],
            selected: {field.beside},
            onSelectionChanged: enabled
                ? (picked) =>
                      change((field) => field.copyWith(beside: picked.first))
                : null,
          ),
        ),
      if (hasWidth && parent == null && !field.field.locked)
        _Setting(
          'Width',
          DropdownButton<int>(
            key: ValueKey(('set-width', key)),
            value: field.width,
            items: [
              for (final width in FieldCell.widths)
                DropdownMenuItem(
                  value: width,
                  child: Text(width == 0 ? 'Auto' : '$width%'),
                ),
            ],
            onChanged: enabled
                ? (width) => change((field) => field.copyWith(width: width))
                : null,
          ),
        ),
      // Set in an earlier version; it can only be taken away here.
      if (condition != null)
        _Setting(
          'Only when $condition has a value',
          TextButton(
            key: ValueKey(('clear-condition', key)),
            onPressed: enabled
                ? () => change((field) => field.withoutCondition())
                : null,
            child: const Text('Show always'),
          ),
        ),
      if (siblings.length > 1)
        _Setting(
          'Order',
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (by, icon, way) in const [
                (-1, Icons.arrow_upward, 'up'),
                (1, Icons.arrow_downward, 'down'),
              ])
                IconButton(
                  tooltip: 'Move ${field.name} $way',
                  color: context.scheme.text,
                  icon: Icon(icon),
                  onPressed:
                      enabled && at + by >= 0 && at + by < siblings.length
                      ? () => onChanged(outline.step(key, by))
                      : null,
                ),
            ],
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const Divider(height: 1, indent: 20, endIndent: 20),
          row,
        ],
      ],
    );
  }
}
