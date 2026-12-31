import 'package:flutter/material.dart';
import 'package:multimax/app/data/constants/app_theme.dart';

/// Item Names that say the same are shown once.
bool sameItemName(String? a, String? b) {
  String plain(String? name) =>
      (name ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return plain(a) == plain(b);
}

/// Text so large that figures go below what they belong to.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.15;

/// So large that a name and its value may not fit on one line.
bool _isHugeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.5;

TextStyle? _nameStyle(BuildContext context) => Theme.of(
  context,
).textTheme.bodySmall?.copyWith(color: context.scheme.textMuted);

/// '[label]  [value]', or the value alone when labels are hidden. A screen
/// reader names it either way.
class PackingField extends StatelessWidget {
  const PackingField(
    this.label,
    this.value, {
    super.key,
    required this.labelled,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool labelled;

  /// Leads the fields it is with.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shown = Text(
      value,
      style: (strong ? text.titleSmall : text.bodySmall)?.copyWith(
        color: context.scheme.text,
      ),
      semanticsLabel: labelled ? null : '$label $value',
    );
    if (!labelled) return shown;
    final name = ConstrainedBox(
      // The values under each other start at the same place.
      constraints: BoxConstraints(
        minWidth: MediaQuery.textScalerOf(context).scale(68),
      ),
      child: Text(label, style: _nameStyle(context)),
    );
    if (_isHugeText(context)) {
      return Wrap(
        spacing: AppSpace.s2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [name, shown],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        name,
        const SizedBox(width: AppSpace.s1),
        Expanded(child: shown),
      ],
    );
  }
}

/// '[value] [uom]' under or, [inline], beside its [label].
class PackingFigure extends StatelessWidget {
  const PackingFigure(
    this.label,
    this.value,
    this.uom, {
    super.key,
    required this.labelled,
    this.strong = false,
    this.inline = false,
  });

  final String label;
  final String value;
  final String uom;
  final bool labelled;
  final bool strong;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = Text(label, style: _nameStyle(context));
    final figure = [
      Text(
        value,
        style: (strong ? text.titleMedium : text.bodySmall)?.copyWith(
          color: context.scheme.text,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
        ),
        semanticsLabel: labelled ? null : '$label $value',
      ),
      if (uom.isNotEmpty) Text(uom, style: _nameStyle(context)),
    ];
    if (inline) {
      return Wrap(
        spacing: AppSpace.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [if (labelled) name, ...figure],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (labelled) name,
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: AppSpace.s1,
          children: figure,
        ),
      ],
    );
  }
}

/// A POS Upload line: its Item Name inside its row number, which is the
/// Invoice Serial Number of the items below it. '1. Card Holder 6 Slot'.
class PackingSerialHeading extends StatelessWidget {
  const PackingSerialHeading({
    super.key,
    required this.serial,
    required this.name,
    required this.labelled,
    this.itemGroup = '',
  });

  /// '0' for rows without one.
  final String serial;
  final String name;
  final bool labelled;

  /// The Item Group all items below it have.
  final String itemGroup;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = Theme.of(context).textTheme;
    final hasSerial = serial != '0';
    final huge = _isHugeText(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (labelled && hasSerial)
          Text(
            ['Invoice Serial Number', if (name.isNotEmpty) 'Item Name'].join(
              '. ',
            ),
            style: _nameStyle(context),
          ),
        Semantics(
          header: true,
          child: Text(
            hasSerial
                ? [serial, if (name.isNotEmpty) name].join('. ')
                : 'No invoice serial',
            style: text.titleSmall?.copyWith(color: scheme.text),
          ),
        ),
        if (huge && itemGroup.isNotEmpty)
          PackingField('Item Group', itemGroup, labelled: labelled),
      ],
    );
    if (huge || itemGroup.isEmpty) return heading;
    return Row(
      crossAxisAlignment: labelled && hasSerial
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Expanded(child: heading),
        const SizedBox(width: AppSpace.s4),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (labelled) Text('Item Group', style: _nameStyle(context)),
              Text(
                itemGroup,
                textAlign: TextAlign.end,
                style: text.bodySmall?.copyWith(
                  color: labelled ? scheme.text : scheme.textMuted,
                ),
                semanticsLabel: labelled ? null : 'Item Group $itemGroup',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What is inside a [PackingSerialHeading]: indented behind a line.
class PackingNested extends StatelessWidget {
  const PackingNested({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
    child: Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s3,
        AppSpace.s2,
        0,
        AppSpace.s2,
      ),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: context.scheme.borderStrong, width: 2),
        ),
      ),
      child: child,
    ),
  );
}
