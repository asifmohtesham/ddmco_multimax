import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/services/database_service.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_field.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_controller.dart';
import 'package:multimax/app/modules/global_widgets/report_fields/report_fields_layout.dart';

class _Database extends Fake implements DatabaseService {
  final config = <String, String>{};
  var failSaves = false;

  @override
  Future<String?> getConfig(String key) async => config[key];

  @override
  Future<void> saveConfig(String key, String value) async {
    if (failSaves) throw StateError('disk full');
    config[key] = value;
  }
}

final _definition = const ReportFieldsDefinition(
  id: 'cards',
  sections: [(id: 's', title: 'S')],
  fields: [],
  alwaysShown: '',
).immutable();

class _Fields extends Fake implements ReportFieldsController {
  @override
  FieldsScope? scope;

  @override
  late final Rx<FieldsState> state = Rx(_state(0));

  static FieldsState _state(int revision) => (
    definition: _definition,
    snapshot: (
      overrides: const <String, bool>{},
      revision: revision,
      loaded: true,
      saving: false,
      failure: null,
    ),
    binding: false,
    sessionOnly: false,
    resetting: false,
    retrying: false,
    pendingKeys: const <String>{},
  );

  void signIn(FieldsScope? next) {
    scope = next;
    state.value = _state(state.value.snapshot.revision + 1);
  }
}

const _asif = (site: 'erp.example', user: 'a@example.com');
const _noor = (site: 'erp.example', user: 'n@example.com');

void main() {
  late _Database database;
  late _Fields fields;
  late ReportFieldsLayoutController layout;

  setUp(() {
    database = _Database();
    fields = _Fields();
    layout = ReportFieldsLayoutController(fields: fields, database: database);
  });
  tearDown(() => layout.dispose());

  Future<void> settle() => pumpEventQueue();

  test('the order and columns are saved per site and user', () async {
    fields.scope = _asif;
    layout.bind();
    await settle();
    expect(layout.layout.value, defaultFieldsLayout);

    layout.setOrder(['b', 'a']);
    layout.setColumns(3);
    await settle();
    final key = ReportFieldsLayoutController.configKey('cards', _asif);
    expect(jsonDecode(database.config[key]!), {
      'order': ['b', 'a'],
      'columns': 3,
      'cells': {},
    });

    // Another user starts from the defaults; the first finds theirs again.
    fields.signIn(_noor);
    await settle();
    expect(layout.layout.value, defaultFieldsLayout);
    fields.signIn(_asif);
    await settle();
    expect(layout.layout.value.order, ['b', 'a']);
    expect(layout.layout.value.columns, 3);

    layout.reset();
    await settle();
    expect(layout.layout.value, defaultFieldsLayout);
    expect(jsonDecode(database.config[key]!), {
      'order': [],
      'columns': 0,
      'cells': {},
    });
  });

  test(
    'cell settings are saved, read back and dropped at the defaults',
    () async {
      fields.scope = _asif;
      layout.bind();
      await settle();
      const cell = FieldCell(
        nested: [NestedField(key: 'b', style: NestedStyle.bold, label: true)],
        horizontal: true,
        width: 50,
        showWhen: 'b',
      );
      layout.setCell('a', cell);
      await settle();
      final key = ReportFieldsLayoutController.configKey('cards', _asif);
      expect(jsonDecode(database.config[key]!)['cells'], {
        'a': {
          'nested': [
            {'key': 'b', 'style': 'bold', 'label': true},
          ],
          'horizontal': true,
          'width': 50,
          'showWhen': 'b',
        },
      });
      expect(cellOf(layout.layout.value, 'a').fraction, .5);
      expect(cellOf(layout.layout.value, 'b').isDefault, isTrue);

      fields.signIn(_noor);
      fields.signIn(_asif);
      await settle();
      final read = cellOf(layout.layout.value, 'a');
      expect(read.nested, cell.nested);
      expect(read.horizontal, isTrue);
      expect(read.width, 50);
      expect(read.showWhen, 'b');

      // Back at the defaults the entry goes; the order and columns stay.
      layout.setColumns(2);
      layout.setCell('a', const FieldCell());
      await settle();
      expect(layout.layout.value.cells, isEmpty);
      expect(jsonDecode(database.config[key]!), {
        'order': [],
        'columns': 2,
        'cells': {},
      });
    },
  );

  test('a screen\'s own defaults apply until the user changes them', () async {
    const start = (
      order: <String>[],
      columns: 0,
      cells: {
        'a': FieldCell(
          nested: [NestedField(key: 'b', style: NestedStyle.secondary, label: false)],
        ),
      },
    );
    final own = ReportFieldsLayoutController(
      fields: fields,
      database: database,
      defaults: start,
    );
    addTearDown(own.dispose);
    // A layout saved before cells existed keeps its order and the default
    // cells.
    final key = ReportFieldsLayoutController.configKey('cards', _asif);
    database.config[key] = jsonEncode({
      'order': ['b', 'a'],
      'columns': 2,
    });
    fields.scope = _asif;
    own.bind();
    await settle();
    expect(own.layout.value.order, ['b', 'a']);
    expect(own.layout.value.cells, start.cells);

    // Taking the nested field out is kept, not undone by the defaults.
    own.setCell('a', const FieldCell());
    await settle();
    fields.signIn(_noor);
    await settle();
    expect(own.layout.value, start);
    fields.signIn(_asif);
    await settle();
    expect(own.layout.value.cells, isEmpty);

    own.reset();
    await settle();
    expect(own.layout.value, start);
  });

  test('a new user starts with an earlier choice, a reset does not', () async {
    var start = (order: <String>['b'], columns: 0, cells: <String, FieldCell>{});
    final own = ReportFieldsLayoutController(
      fields: fields,
      database: database,
      initial: () => start,
    );
    addTearDown(own.dispose);
    fields.scope = _asif;
    own.bind();
    await settle();
    expect(own.layout.value, start);
    own.setColumns(2);
    own.reset();
    await settle();
    fields.signIn(_noor);
    fields.signIn(_asif);
    await settle();
    expect(own.layout.value.order, isEmpty);
  });

  test('label, text and a hidden nested field are read back', () {
    const cell = FieldCell(
      nested: [
        NestedField(
          key: 'b',
          style: NestedStyle.normal,
          label: true,
          shown: false,
        ),
      ],
      label: false,
      style: NestedStyle.secondary,
    );
    final read = FieldCell.fromJson(jsonDecode(jsonEncode(cell.toJson())));
    expect(read.nested, cell.nested);
    expect(read.label, isFalse);
    expect(read.style, NestedStyle.secondary);
    expect(const FieldCell(label: false).isDefault, isFalse);
  });

  test('a stored cell keeps what the app can use', () {
    final cell = FieldCell.fromJson({
      'nested': [
        {'key': 'b', 'style': 'loud', 'label': 1},
        {'key': 'b', 'style': 'bold'},
        {'style': 'bold'},
        'c',
      ],
      'horizontal': 'yes',
      'width': 40,
      'showWhen': 3,
    });
    expect(cell.nested, [
      NestedField(key: 'b', style: NestedStyle.secondary, label: false),
    ]);
    expect(cell.horizontal, isFalse);
    expect(cell.width, 0);
    expect(cell.showWhen, isNull);
    expect(FieldCell.fromJson('nonsense').isDefault, isTrue);
    expect(const FieldCell(width: 33).fraction, closeTo(1 / 3, 1e-9));
  });

  test(
    'a stored value the app cannot use falls back to the defaults',
    () async {
      final key = ReportFieldsLayoutController.configKey('cards', _asif);
      database.config[key] = jsonEncode({
        'order': ['a', 7, 'b'],
        'columns': 9,
      });
      fields.scope = _asif;
      layout.bind();
      await settle();
      expect(layout.layout.value.order, ['a', 'b']);
      expect(layout.layout.value.columns, 0);

      database.config[key] = 'not json';
      fields.signIn(_noor);
      fields.signIn(_asif);
      await settle();
      expect(layout.layout.value, defaultFieldsLayout);
    },
  );

  test('without a signed-in owner the layout lasts for the session', () async {
    layout.bind();
    layout.setColumns(2);
    await settle();
    expect(layout.layout.value.columns, 2);
    expect(database.config, isEmpty);
    expect(layout.saveFailed.value, isFalse);
  });

  test('a failed save is flagged and cleared by the next good one', () async {
    fields.scope = _asif;
    layout.bind();
    await settle();
    database.failSaves = true;
    layout.setColumns(2);
    await settle();
    expect(layout.layout.value.columns, 2);
    expect(layout.saveFailed.value, isTrue);

    database.failSaves = false;
    layout.setColumns(4);
    await settle();
    expect(layout.saveFailed.value, isFalse);
  });
}
