// An open form must repaint its header when the phone switches between light
// and dark, or the user picks another accent. The screen rebuilds in the same
// frame as the theme, and SliverPersistentHeader then drops the header's own
// pending rebuild unless the delegate's shouldRebuild compares the theme.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/global_widgets/doctype_form_header.dart';
import 'package:multimax/main.dart';

Widget _host(ThemeMode mode, {AppAccent accent = AppAccent.brand}) {
  return MaterialApp(
    theme: buildAppTheme(AppScheme.light, Brightness.light, accent: accent),
    darkTheme: buildAppTheme(AppScheme.dark, Brightness.dark, accent: accent),
    themeMode: mode,
    home: Builder(
      // Depends on the theme, as every form screen does.
      builder: (context) => Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        body: const CustomScrollView(
          slivers: [
            _Header(),
            SliverToBoxAdapter(child: SizedBox(height: 1200)),
          ],
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return DocTypeFormHeader(
      title: 'KA-2026-00001',
      docType: 'POS Upload',
      statusLabel: 'Pending',
      onReload: () {},
    );
  }
}

void _expectHeaderMatchesTheme(WidgetTester tester) {
  final header = find.byType(DocTypeFormHeader);
  final colors = Theme.of(tester.element(header)).colorScheme;
  final bar = tester.widget<Material>(
    find.descendant(of: header, matching: find.byType(Material)).first,
  );
  expect(bar.color, colors.primary);
  final title = tester
      .widgetList<Text>(find.text('KA-2026-00001'))
      .firstWhere((t) => (t.style?.fontSize ?? 0) >= 20);
  expect(title.style?.color, colors.onPrimary);
}

void main() {
  testWidgets('an open form header follows a light/dark switch both ways', (
    tester,
  ) async {
    Color primary() => Theme.of(
      tester.element(find.byType(DocTypeFormHeader)),
    ).colorScheme.primary;

    await tester.pumpWidget(_host(ThemeMode.light));
    await tester.pumpAndSettle();
    _expectHeaderMatchesTheme(tester);
    final light = primary();

    await tester.pumpWidget(_host(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(primary(), isNot(light), reason: 'the switch must change the colour');
    _expectHeaderMatchesTheme(tester);

    await tester.pumpWidget(_host(ThemeMode.light));
    await tester.pumpAndSettle();
    _expectHeaderMatchesTheme(tester);
  });

  testWidgets('a collapsed form header follows a light/dark switch', (
    tester,
  ) async {
    await tester.pumpWidget(_host(ThemeMode.light));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(ThemeMode.dark));
    await tester.pumpAndSettle();
    _expectHeaderMatchesTheme(tester);
  });

  testWidgets('an open form header follows an accent change', (tester) async {
    await tester.pumpWidget(_host(ThemeMode.light));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(ThemeMode.light, accent: AppAccent.blue));
    await tester.pumpAndSettle();
    _expectHeaderMatchesTheme(tester);
  });
}
