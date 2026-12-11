import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/providers/customer_provider.dart';
import 'package:multimax/app/data/providers/pos_upload_provider.dart';
import 'package:multimax/app/data/providers/print_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/global_widgets/document_print_sheet.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_controller.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_screen.dart';

import '../helpers/print_fakes.dart';

Response _ok(List<Map<String, dynamic>> rows) => Response(
  requestOptions: RequestOptions(path: ''),
  statusCode: 200,
  data: {'data': rows},
);

class _FakePosUploadProvider extends PosUploadProvider {
  @override
  Future<Response> getPosUploads({
    int limit = 50,
    int limitStart = 0,
    Map<String, dynamic>? filters,
    List<List<dynamic>>? orFilterTuples,
    String orderBy = 'modified desc',
  }) async => _ok([
    for (final n in [1, 2])
      {
        'name': 'PU-000$n',
        'customer': 'CUST-$n',
        'date': '2026-07-0$n',
        'modified': '2026-07-0$n 10:00:00',
        'status': 'Pending',
      },
  ]);
}

class _FakeCustomerProvider extends CustomerProvider {
  @override
  Future<Response> getCustomers({int limit = 0, String? searchTerm}) async =>
      _ok(const []);
}

void main() {
  late FakePrintProvider printer;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall call) async => r'C:\temp\test_cookies',
        );
  });

  setUp(() {
    Get.testMode = true;
    Get.put(ApiProvider());
    Get.put<PosUploadProvider>(_FakePosUploadProvider());
    Get.put<CustomerProvider>(_FakeCustomerProvider());
    printer = FakePrintProvider();
    Get.put<PrintProvider>(printer);
    Get.put<PrintOutput>(FakePrintOutput());
    Get.put(PosUploadController());
  });
  tearDown(Get.reset);

  Future<void> pumpList(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      GetMaterialApp(
        home: const PosUploadScreen(),
        getPages: [
          GetPage(
            name: AppRoutes.POS_UPLOAD_FORM,
            page: () => const Scaffold(body: Text('form opened')),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder spinner() => find.byKey(const ValueKey('row-print-spinner'));

  testWidgets('long-press shows the row spinner, then the print sheet', (
    tester,
  ) async {
    printer.canPrintGate = Completer<bool>();
    await pumpList(tester);

    await tester.longPress(find.text('PU-0001'));
    await tester.pump();
    expect(spinner(), findsOneWidget);
    expect(printer.permissionChecks, ['PU-0001']);

    // A second long-press while busy is ignored.
    await tester.longPress(find.text('PU-0002'));
    await tester.pump();
    expect(printer.permissionChecks, ['PU-0001']);

    printer.canPrintGate!.complete(true);
    await tester.pumpAndSettle();
    expect(spinner(), findsNothing);
    expect(find.byType(DocumentPrintSheet), findsOneWidget);
    expect(find.text('Print POS Upload PU-0001'), findsOneWidget);
  });

  testWidgets('no permission: a message and no sheet', (tester) async {
    printer.canPrintResult = false;
    await pumpList(tester);

    await tester.longPress(find.text('PU-0002'));
    await tester.pumpAndSettle();
    expect(find.byType(DocumentPrintSheet), findsNothing);
    expect(
      find.text("You don't have permission to print POS Upload PU-0002."),
      findsOneWidget,
    );
    expect(spinner(), findsNothing);
  });

  testWidgets('the server cannot be asked: the sheet still opens', (
    tester,
  ) async {
    printer.canPrintResult = StateError('offline');
    await pumpList(tester);

    await tester.longPress(find.text('PU-0001'));
    await tester.pumpAndSettle();
    expect(find.byType(DocumentPrintSheet), findsOneWidget);
    expect(spinner(), findsNothing);
  });

  testWidgets('a tap still opens the form', (tester) async {
    await pumpList(tester);
    await tester.tap(find.text('PU-0001'));
    await tester.pumpAndSettle();
    expect(find.text('form opened'), findsOneWidget);
    expect(printer.permissionChecks, isEmpty);
  });
}
