import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_customer_note.dart';

PosUpload _upload(Map<String, dynamic> json) => PosUpload.fromJson(json);

void main() {
  group('posUploadCustomerNote', () {
    test('no field on the site: no note', () {
      expect(posUploadCustomerNote(_upload({'customer': 'ACME LLC'})), isNull);
    });

    test('linked to the imported name itself: no note', () {
      expect(
        posUploadCustomerNote(
          _upload({'customer': 'ACME LLC ', 'customer_link': 'ACME LLC'}),
        ),
        isNull,
      );
    });

    test('linked to another record: names it, not a warning', () {
      final note = posUploadCustomerNote(
        _upload({'customer': 'acme', 'customer_link': 'ACME LLC'}),
      );
      expect(note?.text, 'Customer record: ACME LLC');
      expect(note?.warning, isFalse);
    });

    test('unmatched: warns and says where to fix it', () {
      final note = posUploadCustomerNote(
        _upload({'customer': 'Walk-in', 'customer_link': null}),
      );
      expect(note?.warning, isTrue);
      expect(note?.text, contains('Linked Customer'));
    });
  });
}
