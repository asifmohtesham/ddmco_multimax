import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/data/models/workflow_action.dart';
import 'package:multimax/app/modules/pos_upload/form/pos_upload_next_step.dart';

void main() {
  const action = WorkflowAction(
    label: 'Any action',
    nextState: 'Any state',
    icon: 'forward',
  );

  test('the card names a status exactly as the server does', () {
    for (final status in [
      'To Deliver',
      'Out for Delivery',
      'Delivered',
      'Completed',
      'Cancelled',
      'A status this app has never seen',
    ]) {
      for (final primary in [null, action]) {
        final step = posUploadNextStep(
          upload: PosUpload.fromJson({'name': 'KA-1', 'status': status}),
          progress: null,
          primary: primary,
        );
        expect(step.title, status);
      }
    }
  });
}
