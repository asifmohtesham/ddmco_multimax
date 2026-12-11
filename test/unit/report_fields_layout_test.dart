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
    expect(jsonDecode(database.config[key]!), {'order': [], 'columns': 0});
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
