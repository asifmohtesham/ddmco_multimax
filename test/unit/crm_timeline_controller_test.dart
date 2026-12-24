import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';

import '../support/crm_test_kit.dart';

const _activities = 'crm.api.activities.get_activities';

void main() {
  late CrmTimelineController timeline;

  setUp(() {
    setUpCrm();
    crmApi.docs['FCRM Note'] = [
      {
        'name': 'N1',
        'title': 'Visit',
        'content': '<p>Liked the <b>samples</b></p>',
        'modified': 'first',
      },
    ];
    crmApi.messages[_activities] = [[], [], crmApi.docs['FCRM Note'], [], []];
    timeline = CrmTimelineController(doctype: 'CRM Lead', name: 'L1');
  });
  tearDown(Get.reset);

  test('a note is saved on its record, as HTML', () async {
    final error = await timeline.saveNote(
      title: 'Call',
      text: 'Wants 5 < 6\nand a price',
    );
    expect(error, isNull);
    expect(crmApi.of('create', 'FCRM Note').single.data, {
      'title': 'Call',
      'content': '<p>Wants 5 &lt; 6</p><p>and a price</p>',
      'reference_doctype': 'CRM Lead',
      'reference_docname': 'L1',
    });
    expect(crmApi.of('call', _activities), hasLength(1));
  });

  test('a blank title becomes the first line, at most 60 characters', () async {
    await timeline.saveNote(title: ' ', text: '\n${'a' * 80}\nsecond');
    expect(crmApi.of('create').single.data['title'], 'a' * 60);
  });

  test('an empty note is refused without a request', () async {
    expect(await timeline.saveNote(title: '', text: ' '), 'Write something first');
    expect(crmApi.of('create'), isEmpty);
  });

  test('an unchanged note sends nothing, a new title leaves the text alone', () async {
    await timeline.load();
    final note = timeline.timeline.value.notes.single;
    expect(
      await timeline.saveNote(name: 'N1', title: 'Visit', text: note.plainText),
      isNull,
    );
    expect(crmApi.of('update'), isEmpty);
    await timeline.saveNote(name: 'N1', title: 'Visit 2', text: note.plainText);
    expect(crmApi.of('update').single.data,
        {'title': 'Visit 2', 'modified': 'first'});
  });

  test('a refused note reports the reason; a second tap waits', () async {
    final gate = Completer<void>();
    crmApi.before = (r) async {
      if (r.verb != 'create') return;
      await gate.future;
      throw crmError(403, message: 'Not permitted');
    };
    final first = timeline.saveNote(title: 'A', text: 'b');
    await timeline.saveNote(title: 'A', text: 'b');
    gate.complete();
    expect(await first, 'Not permitted');
    expect(crmApi.of('create'), hasLength(1));
    expect(timeline.isSavingNote.value, isFalse);
  });

  test('a note is deleted and the list read again', () async {
    expect(await timeline.deleteNote('N1'), isNull);
    expect(crmApi.of('delete').single.name, 'N1');
    expect(crmApi.of('call', _activities), hasLength(1));
  });
}
