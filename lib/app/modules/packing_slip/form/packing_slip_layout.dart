import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/global_widgets/layout_choice_sheet.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';

/// How the Packing Slip form is laid out. All can do the same things; each
/// user picks one, and it is kept on the phone.
enum PackingSlipLayout {
  caseAndRest(
    'Case and rest',
    'The open case on top, what is still to pack below it.',
  ),
  checklist(
    'Checklist',
    'The whole Delivery Note in one list, with the cases along the top.',
  ),
  tabs(
    'Tabs',
    'The earlier screen: Details and Items in tabs, items in cards that open.',
  );

  const PackingSlipLayout(this.label, this.description);

  final String label;
  final String description;

  static String get _user => Get.isRegistered<AuthenticationController>()
      ? Get.find<AuthenticationController>().currentUser.value?.id ?? ''
      : '';

  /// The signed-in user's choice.
  static PackingSlipLayout get saved {
    final name = Get.find<StorageService>().getPackingSlipLayout(_user);
    return values.asNameMap()[name] ?? caseAndRest;
  }

  static Future<void> _save(PackingSlipLayout layout) async {
    if (Get.isRegistered<PackingSlipFormController>()) {
      Get.find<PackingSlipFormController>().useLayout(layout);
    }
    await Get.find<StorageService>().savePackingSlipLayout(_user, layout.name);
  }

  List<Widget> _sketch(AppScheme scheme) {
    const box = LayoutSketch.box;
    final line = scheme.border;
    Widget pair(double height, Color first, Color second) => Row(
      children: [
        Expanded(child: box(height, first)),
        const SizedBox(width: 3),
        Expanded(child: box(height, second)),
      ],
    );
    return switch (this) {
      caseAndRest => [
        box(5, scheme.primary, width: 20),
        box(5, line),
        box(5, line),
        const Spacer(),
        pair(9, line, line),
        pair(9, line, line),
        box(6, scheme.primary),
      ],
      checklist => [
        pair(5, line, scheme.primary),
        for (var row = 0; row < 5; row++) box(6, line),
        const Spacer(),
        box(6, scheme.primary),
      ],
      tabs => [
        pair(3, line, scheme.primary),
        for (var card = 0; card < 3; card++) box(12, line),
        const Spacer(),
        box(6, line),
      ],
    };
  }
}

/// Lets the user pick a layout.
Future<void> choosePackingSlipLayout() async {
  final picked = await showLayoutChoice(
    title: 'Packing Slip screen layout',
    current: PackingSlipLayout.saved,
    choices: [
      for (final layout in PackingSlipLayout.values)
        LayoutChoice(
          value: layout,
          label: layout.label,
          description: layout.description,
          sketch: layout._sketch,
        ),
    ],
  );
  if (picked != null) await PackingSlipLayout._save(picked);
}
