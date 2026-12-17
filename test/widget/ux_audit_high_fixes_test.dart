// Regression tests for the High findings of the 15/12/2026 UX audit
// (Figma: "Multimax — UX audit (erp-testing, 15/12/2026)").
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/about/about_controller.dart';
import 'package:multimax/app/modules/global_widgets/doctype_list_header.dart';
import 'package:multimax/app/modules/global_widgets/main_app_bar.dart';
import 'package:multimax/app/modules/session_defaults/session_defaults_controller.dart';
import 'package:multimax/app/modules/session_defaults/session_defaults_screen.dart';
import 'package:multimax/main.dart' show buildAppTheme;

class _FakeBox {
  final Map<String, dynamic> _m = {};
  T? read<T>(String key) => _m[key] as T?;
  Future<void> write(String key, dynamic value) async => _m[key] = value;
  bool hasData(String key) => _m.containsKey(key);
  Future<void> remove(String key) async => _m.remove(key);
}

class _NoLoadSessionDefaults extends SessionDefaultsController {
  _NoLoadSessionDefaults(StorageService s) : super(storage: s);
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  final theme = buildAppTheme(AppScheme.light, Brightness.light);
  tearDown(Get.reset);

  testWidgets('list header: large title sits below the toolbar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          drawer: const Drawer(),
          body: CustomScrollView(
            slivers: [
              const DocTypeListHeader(title: 'Dashboard'),
              const SliverToBoxAdapter(child: SizedBox(height: 2000)),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toolbar = tester.getRect(find.byType(NavigationToolbar));
    final title = tester.getRect(find.text('Dashboard'));
    expect(title.top, greaterThanOrEqualTo(toolbar.bottom));
    // No large empty gap between the toolbar and the title (audit 1.1).
    expect(title.top - toolbar.bottom, lessThanOrEqualTo(24));
  });

  testWidgets('MainAppBar second-row actions use onPrimary ink', (
    tester,
  ) async {
    const key = ValueKey('refresh');
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          appBar: MainAppBar(
            title: 'System Information',
            actions: [
              IconButton(
                tooltip: 'Run checks again',
                icon: const Icon(Icons.refresh, key: key),
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final glyph = tester.widget<RichText>(
      find.descendant(of: find.byKey(key), matching: find.byType(RichText)),
    );
    expect(glyph.text.style?.color, theme.colorScheme.onPrimary);
    expect(find.byTooltip('Run checks again'), findsOneWidget);
  });

  for (final scale in [1.0, 1.3, 1.6]) {
    testWidgets('Save settings label is not clipped at text scale $scale', (
      tester,
    ) async {
      final c = _NoLoadSessionDefaults(StorageService.withStorage(_FakeBox()))
        ..isLoading.value = false
        ..isLoadingWarehouses.value = false;
      Get.put<SessionDefaultsController>(c);

      await tester.pumpWidget(
        GetMaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const SessionDefaultsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final button = tester.getRect(
        find.ancestor(
          of: find.text('Save settings'),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      final label = tester.getRect(find.text('Save settings'));
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text('Save settings'),
      );
      // A label squeezed below its natural height paints its descenders
      // outside its box, where the button clips them.
      expect(
        paragraph.size.height,
        greaterThanOrEqualTo(
          paragraph.getMaxIntrinsicHeight(paragraph.size.width) - 0.5,
        ),
      );
      expect(button.top, lessThanOrEqualTo(label.top));
      expect(button.bottom, greaterThanOrEqualTo(label.bottom));
      expect(button.height, greaterThanOrEqualTo(48));
    });
  }

  group('System Information server details', () {
    test('parses get_versions into app → version', () {
      final versions = ApiProvider.appVersionsFromResponse({
        'message': {
          'frappe': {'title': 'Frappe Framework', 'version': '16.56.0'},
          'erpnext': {'title': 'ERPNext', 'version': '16.55.1'},
          'hrms': {'title': 'Frappe HR', 'version': ' 16.53.0 '},
          'broken': {'title': 'No version'},
        },
      });
      expect(versions, {
        'frappe': '16.56.0',
        'erpnext': '16.55.1',
        'hrms': '16.53.0',
      });
      expect(ApiProvider.appVersionsFromResponse(null), isEmpty);
      expect(ApiProvider.appVersionsFromResponse({'message': 'x'}), isEmpty);
    });

    test('site label is the host, keeping a non-default port', () {
      expect(AboutController.siteLabel('https://erp.domain.com'), 'erp.domain.com');
      expect(AboutController.siteLabel('https://erp.domain.com/'), 'erp.domain.com');
      expect(
        AboutController.siteLabel('http://10.0.0.5:8000'),
        '10.0.0.5:8000',
      );
      expect(AboutController.siteLabel(''), '');
    });
  });
}
