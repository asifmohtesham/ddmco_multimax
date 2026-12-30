import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/modules/global_widgets/inline_banner.dart';

void main() {
  testWidgets('a failure shows a bold title, the reason and a close button', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    final reason = 'Row 1: 6 units are needed in the warehouse. ' * 3;
    AppNotification.failure(Exception(reason), 'Submit failed');
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.text('Submit failed'));
    expect(title.style?.fontWeight, FontWeight.bold);
    expect(find.text(reason.trim()), findsOneWidget);

    // Long enough to read: still there after the usual three seconds.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Submit failed'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Submit failed'), findsNothing);
  });

  testWidgets('a very long reason scrolls instead of overflowing', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    AppNotification.failure(Exception('Row is not valid. ' * 200), 'Save failed');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(SnackBar)).height, lessThan(400));
  });

  testWidgets('the announced live region holds the title and the reason', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    AppNotification.failure(Exception('Row 1 is short'), 'Save failed');
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('Row 1 is short')),
      isSemantics(label: 'Save failed\nRow 1 is short', isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('a banner shows the whole reason on a narrow phone', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final text = 'Insufficient Stock\n${'6 units are needed in WH-1. ' * 6}';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              InlineBanner(visible: true, message: text, type: BannerType.error),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
  });
}
