import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';

void main() {
  group('AsyncIconButton', () {
    testWidgets('shows the icon and fires onPressed when not busy',
        (tester) async {
      final busy = false.obs;
      addTearDown(busy.close);
      var taps = 0;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AsyncIconButton(
            busy: busy,
            onPressed: () => taps++,
            icon: const Icon(Icons.receipt_long),
            tooltip: 'Create',
          ),
        ),
      ));

      expect(find.byIcon(Icons.receipt_long), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.byType(IconButton));
      expect(taps, 1);
    });

    testWidgets('shows a spinner and disables the button while busy',
        (tester) async {
      final busy = false.obs;
      addTearDown(busy.close);
      var taps = 0;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AsyncIconButton(
            busy: busy,
            onPressed: () => taps++,
            icon: const Icon(Icons.receipt_long),
          ),
        ),
      ));

      busy.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200)); // settle the cross-fade

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.receipt_long), findsNothing);

      // Disabled: tapping does nothing (re-entrancy protection).
      await tester.tap(find.byType(IconButton));
      expect(taps, 0);
    });

    testWidgets('cross-fades between icon and spinner instead of an instant swap',
        (tester) async {
      final busy = false.obs;
      addTearDown(busy.close);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AsyncIconButton(
            busy: busy,
            onPressed: () {},
            icon: const Icon(Icons.receipt_long),
          ),
        ),
      ));

      expect(
        find.descendant(
            of: find.byType(IconButton), matching: find.byType(AnimatedSwitcher)),
        findsOneWidget,
      );

      busy.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200)); // settle the cross-fade

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.receipt_long), findsNothing);
    });

    testWidgets(
        'repaints inside a SliverPersistentHeader extraAction without scroll '
        '(carries its own Obx)', (tester) async {
      final busy = false.obs;
      addTearDown(busy.close);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              DocTypeFormHeader(
                title: 'PO-1',
                docType: 'Purchase Order',
                extraActions: [
                  AsyncIconButton(
                    busy: busy,
                    onPressed: () {},
                    icon: const Icon(Icons.receipt_long),
                  ),
                ],
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 1000)),
            ],
          ),
        ),
      ));

      expect(find.byIcon(Icons.receipt_long), findsOneWidget);

      busy.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200)); // settle the cross-fade

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.receipt_long), findsNothing);
    });
  });

  group('AsyncFilledButton', () {
    testWidgets('shows label + icon and fires onPressed when not busy',
        (tester) async {
      final busy = false.obs;
      addTearDown(busy.close);
      var taps = 0;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AsyncFilledButton(
            busy: busy,
            onPressed: () => taps++,
            icon: const Icon(Icons.receipt_long),
            label: 'Create Purchase Receipt',
            loadingLabel: 'Creating…',
          ),
        ),
      ));

      expect(find.text('Create Purchase Receipt'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.byType(FilledButton));
      expect(taps, 1);
    });

    testWidgets('shows spinner + loadingLabel and disables while busy',
        (tester) async {
      final busy = false.obs;
      addTearDown(busy.close);
      var taps = 0;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AsyncFilledButton(
            busy: busy,
            onPressed: () => taps++,
            icon: const Icon(Icons.receipt_long),
            label: 'Create Purchase Receipt',
            loadingLabel: 'Creating…',
          ),
        ),
      ));

      busy.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200)); // settle the cross-fade

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Creating…'), findsOneWidget);
      expect(find.text('Create Purchase Receipt'), findsNothing);

      await tester.tap(find.byType(FilledButton));
      expect(taps, 0);
    });

    for (final brightness in Brightness.values) {
      testWidgets(
          'spinner stands out on the disabled fill by default '
          '(${brightness.name})', (tester) async {
        final busy = true.obs;
        addTearDown(busy.close);
        final theme = ThemeData(brightness: brightness);

        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: AsyncFilledButton(
              busy: busy,
              onPressed: () {},
              icon: const Icon(Icons.print_outlined),
              label: 'Print',
            ),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 200));

        final spinner = tester.widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        );
        expect(spinner.color, theme.colorScheme.onSurface);
        // Material's disabled fill is onSurface at 12% over the surface.
        final fill = Color.alphaBlend(
          theme.colorScheme.onSurface.withValues(alpha: 0.12),
          theme.colorScheme.surface,
        );
        expect(
          _contrast(spinner.color!, fill),
          greaterThanOrEqualTo(3.0),
          reason: 'a spinner is a graphical object: WCAG 1.4.11 needs 3:1',
        );
      });
    }

    testWidgets('spinner follows a style that keeps the button coloured',
        (tester) async {
      final busy = true.obs;
      addTearDown(busy.close);
      const fill = Color(0xFF7A1020);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AsyncFilledButton(
            busy: busy,
            onPressed: () {},
            icon: const Icon(Icons.refresh),
            label: 'Retry',
            style: FilledButton.styleFrom(
              disabledBackgroundColor: fill,
              disabledForegroundColor: Colors.white,
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .color,
        Colors.white,
      );
    });

    testWidgets('cross-fades between icon and spinner instead of an instant swap',
        (tester) async {
      final busy = false.obs;
      addTearDown(busy.close);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AsyncFilledButton(
            busy: busy,
            onPressed: () {},
            icon: const Icon(Icons.receipt_long),
            label: 'Create Purchase Receipt',
            loadingLabel: 'Creating…',
          ),
        ),
      ));

      expect(
        find.descendant(
            of: find.byType(FilledButton), matching: find.byType(AnimatedSwitcher)),
        findsOneWidget,
      );

      busy.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.receipt_long), findsNothing);
    });
  });
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
