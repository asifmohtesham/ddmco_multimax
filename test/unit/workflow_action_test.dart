import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';

WorkflowAction _parse(Object? inputs) => WorkflowAction.fromTransition({
  'action': 'Act',
  'next_state': 'Done',
  'custom_action_inputs': inputs,
})!;

void main() {
  test('a row without an action or next state is skipped', () {
    expect(WorkflowAction.fromTransition({'action': 'A'}), isNull);
    expect(WorkflowAction.fromTransition({'next_state': 'B'}), isNull);
    expect(WorkflowAction.fromTransition('A'), isNull);
  });

  test('blank or missing inputs mean a plain confirmation', () {
    for (final raw in [null, '', '  ', '[]']) {
      final action = _parse(raw);
      expect(action.isSupported, isTrue, reason: '$raw');
      expect(action.inputs, isEmpty, reason: '$raw');
    }
  });

  test('inputs already decoded by the server are read too', () {
    final action = _parse([
      {'fieldname': 'note', 'fieldtype': 'Small Text', 'length': '200'},
    ]);
    expect(action.inputs.single.type, WorkflowInputType.smallText);
    expect(action.inputs.single.maxLength, 200);
    expect(action.inputs.single.label, 'note');
  });

  test('Select options accept lines, strings and value/label maps', () {
    final lines = _parse(
      '[{"fieldname":"r","fieldtype":"Select",'
      '"options":"\\nLate\\nLate\\nOther"}]',
    );
    expect(lines.inputs.single.options.map((o) => o.value), ['Late', 'Other']);
    final maps = _parse([
      {
        'fieldname': 'r',
        'fieldtype': 'Select',
        'options': [
          {'value': 'Late', 'label': 'Delivery delayed'},
          'Other',
        ],
      },
    ]);
    expect(maps.inputs.single.options, const [
      WorkflowInputOption(value: 'Late', label: 'Delivery delayed'),
      WorkflowInputOption(value: 'Other', label: 'Other'),
    ]);
  });

  for (final (label, raw, reason) in [
    ('bad JSON', '[{', 'not valid JSON'),
    ('not a list', '{"fieldname":"x"}', 'not a list'),
    ('no fieldname', '[{"fieldtype":"Data"}]', 'no fieldname'),
    ('unknown type', '[{"fieldname":"x","fieldtype":"Signature"}]', 'Update'),
    ('empty Select', '[{"fieldname":"x","fieldtype":"Select"}]', 'no choices'),
    (
      'Link without DocType',
      '[{"fieldname":"x","fieldtype":"Link"}]',
      'DocType',
    ),
    (
      'duplicate fieldname',
      '[{"fieldname":"x","fieldtype":"Data"},{"fieldname":"x","fieldtype":"Data"}]',
      'twice',
    ),
  ]) {
    test('$label makes the action unsupported, not invisible', () {
      final action = _parse(raw);
      expect(action.isSupported, isFalse);
      expect(action.unsupportedReason, contains(reason));
      expect(action.inputs, isEmpty);
    });
  }

  test('the same action from two roles is one action', () {
    expect(_parse(null), _parse('[]'));
    expect({_parse(null), _parse('')}, hasLength(1));
  });

  group('a state added on the server', () {
    tearDown(() => PosUpload.setWorkflowStates(const []));

    test('takes its Workflow State style colour on the pill', () {
      expect(StatusPill.posUploadDotColor('On Hold'), AppColors.gray500);
      PosUpload.setWorkflowStates([
        const WorkflowStateInfo(name: 'On Hold', style: 'Danger'),
        const WorkflowStateInfo(name: 'Queued', style: 'Info'),
        const WorkflowStateInfo(name: 'Plain'),
      ]);
      expect(StatusPill.posUploadDotColor('On Hold'), AppColors.red500);
      expect(StatusPill.posUploadDotColor('Queued'), AppColors.cyan500);
      expect(StatusPill.posUploadDotColor('Plain'), AppColors.gray500);
      // Built-in statuses keep the Desk list colours.
      expect(StatusPill.posUploadDotColor('In Progress'), AppColors.purple500);
      expect(PosUpload.statuses, containsAllInOrder(['On Hold', 'Cancelled']));
    });

    test('reads states from __workflow_docs, skipping other docs', () {
      final states = WorkflowStateInfo.fromWorkflowDocs([
        {'doctype': 'Workflow', 'name': 'POS Upload Delivery'},
        {'doctype': 'Workflow State', 'name': 'To Deliver', 'style': 'Warning'},
        {'doctype': 'Workflow State', 'name': 'To Deliver', 'style': 'Danger'},
        {'doctype': 'Workflow State', 'name': 'Pending', 'style': ''},
      ]);
      expect(states.map((s) => (s.name, s.style)), [
        ('To Deliver', 'Warning'),
        ('Pending', null),
      ]);
    });
  });
}
