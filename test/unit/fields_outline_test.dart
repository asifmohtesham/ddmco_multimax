import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/fields_outline.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_fields.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_item_fields.dart';

FieldsState _state(
  ReportFieldsDefinition definition, [
  Map<String, bool> ticks = const {},
]) => (
  definition: definition,
  snapshot: (
    overrides: ticks,
    revision: 0,
    loaded: true,
    saving: false,
    failure: null,
  ),
  binding: false,
  sessionOnly: false,
  resetting: false,
  retrying: false,
  pendingKeys: const {},
);

FieldsOutline _packing([FieldsLayout layout = packingSlipFieldsLayout]) =>
    FieldsOutline.of(_state(packingSlipFields), layout);

FieldsOutline _pos(FieldsLayout layout, [Map<String, bool> ticks = const {}]) =>
    FieldsOutline.of(_state(posUploadItemFields, ticks), layout);

/// 'serial(pos_name) image …'; a hidden field has a minus.
String _shape(FieldsOutline outline) => outline.fields
    .map((field) {
      String name(PlacedField it) => '${it.shown ? '' : '-'}${it.key}';
      final kids = field.kids.map(name).join(' ');
      return kids.isEmpty ? name(field) : '${name(field)}($kids)';
    })
    .join(' ');

NestedField _in(String key, {bool label = false}) =>
    NestedField(key: key, style: NestedStyle.secondary, label: label);

void main() {
  const packing =
      'serial(pos_name) image '
      'item_code(item_name variant_of item_group batch_no) qty(uom)';

  test('the default cards', () {
    expect(_shape(_packing()), packing);
    expect(
      _shape(_pos(posUploadItemLayout)),
      'item_name(ref_code) qty(uom) stock_qty(stock_uom) rate(rate_uom) '
      '-conversion_factor -stock_uom_rate amount',
    );
  });

  test('an outline survives being saved', () {
    for (final outline in [_packing(), _pos(posUploadItemLayout)]) {
      final state = _state(
        outline.fields.first.key == 'serial'
            ? packingSlipFields
            : posUploadItemFields,
      );
      final again = FieldsOutline.of(state, outline.toLayout(0));
      expect(_shape(again), _shape(outline));
      expect(
        again.all.map((it) => (it.label, it.style, it.beside)),
        outline.all.map((it) => (it.label, it.style, it.beside)),
      );
    }
  });

  group('a layout saved before the outline', () {
    test('shows a nested field once, though it was ticked too', () {
      final outline = _pos(posUploadItemLayout, {'uom': true});
      expect(outline.all.where((it) => it.key == 'uom'), hasLength(1));
      expect(outline.parentOf('uom')!.key, 'qty');
    });

    test('keeps a nested field that was not ticked', () {
      final outline = _pos((
        order: const ['conversion_factor', 'qty'],
        columns: 0,
        cells: {
          'qty': FieldCell(nested: [_in('conversion_factor')]),
        },
      ));
      expect(outline.shows('conversion_factor'), isTrue);
      expect(outline.parentOf('conversion_factor')!.key, 'qty');
    });

    test('never nests a title, itself, or in a circle', () {
      final outline = _pos((
        order: const ['qty', 'rate'],
        columns: 0,
        cells: {
          'qty': FieldCell(nested: [_in('item_name'), _in('qty'), _in('rate')]),
          'rate': FieldCell(nested: [_in('qty'), _in('gone')]),
        },
      ));
      expect(outline.parentOf('item_name'), isNull);
      expect(outline.parentOf('rate')!.key, 'qty');
      expect(outline.parentOf('qty'), isNull);
      expect(outline.all.length, posUploadItemFields.fields.length);
    });

    test('keeps width and condition', () {
      final field = _pos((
        order: const [],
        columns: 0,
        cells: const {'amount': FieldCell(width: 50, showWhen: 'ref_code')},
      )).find('amount')!;
      expect((field.width, field.showWhen), (50, 'ref_code'));
    });
  });

  group('a drag', () {
    // Rows without batch_no: serial pos_name image item_code item_name
    // variant_of item_group qty uom.
    test('moves a field within the one it is in', () {
      expect(
        _shape(_packing().drop('batch_no', 4, 1)),
        packing.replaceFirst(
          'item_name variant_of item_group batch_no',
          'batch_no item_name variant_of item_group',
        ),
      );
    });

    test('goes into another field, and out on its own', () {
      expect(
        _shape(_packing().drop('batch_no', 9, 1)),
        endsWith('qty(uom batch_no)'),
      );
      expect(
        _shape(_packing().drop('batch_no', 9, 0)),
        endsWith('qty(uom) batch_no'),
      );
    });

    test('nests between the fields with a set place', () {
      expect(
        _shape(_packing().drop('batch_no', 2, 0)),
        startsWith('serial(pos_name batch_no) image'),
      );
      // Nothing goes into an image.
      expect(_shape(_packing().drop('batch_no', 3, 0)), packing);
    });

    test('leaves alone what has its own place', () {
      for (final key in ['serial', 'image', 'item_code', 'qty']) {
        expect(_shape(_packing().drop(key, 0, 1)), packing);
      }
    });

    test('takes what is inside along, and does not nest twice', () {
      final outline = _pos(posUploadItemLayout).drop('rate', 2, 1);
      expect(outline.parentOf('rate'), isNull);
      expect(outline.parentOf('rate_uom')!.key, 'rate');
      expect(outline.fields[1].key, 'rate');
    });

    test('never loses or doubles a field', () {
      final random = Random(7);
      for (final start in [_packing(), _pos(posUploadItemLayout)]) {
        final keys = {for (final it in start.all) it.key};
        final fixed = [
          for (final it in start.fields)
            if (it.field.fixed) it.key,
        ];
        var outline = start;
        for (var i = 0; i < 3000; i++) {
          final key = keys.elementAt(random.nextInt(keys.length));
          outline = switch (random.nextInt(4)) {
            0 => outline.step(key, random.nextBool() ? 1 : -1),
            1 => outline.putInside(
              key,
              random.nextBool()
                  ? null
                  : keys.elementAt(random.nextInt(keys.length)),
            ),
            _ => outline.drop(
              key,
              random.nextInt(keys.length + 1),
              random.nextInt(2),
            ),
          };
          expect(outline.all, hasLength(keys.length));
          expect({for (final it in outline.all) it.key}, keys);
          expect(outline.fields.take(fixed.length).map((it) => it.key), fixed);
          expect(
            outline.all.every((it) => it.kids.every((kid) => kid.kids.isEmpty)),
            isTrue,
          );
        }
      }
    });
  });

  test('a step stays among its own', () {
    final outline = _packing();
    expect(
      outline.step('variant_of', -1).find('item_code')!.kids.first.key,
      'variant_of',
    );
    expect(_shape(outline.step('item_name', -1)), packing);
    expect(_shape(outline.step('qty', -1)), packing);
  });

  test('labels go off and come back as they started', () {
    final start = _packing();
    final off = start.withLabels(false, start);
    expect(start.labelled, isTrue);
    expect(off.labelled, isFalse);
    final on = off.withLabels(true, start);
    expect(on.all.map((it) => it.label), start.all.map((it) => it.label));
    expect(on.find('uom')!.label, isFalse);
    expect(
      _packing(
        withoutLabels(packingSlipFields, packingSlipFieldsLayout),
      ).labelled,
      isFalse,
    );
  });

  test('a hidden field takes what is inside with it', () {
    final outline = _packing()
        .putInside('variant_of', null)
        .putInside('batch_no', 'variant_of')
        .update('variant_of', (field) => field.copyWith(shown: false));
    expect(outline.shows('batch_no'), isFalse);
    expect(outline.find('batch_no')!.shown, isTrue);
  });
}
