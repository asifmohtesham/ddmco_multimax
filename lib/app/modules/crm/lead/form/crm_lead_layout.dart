import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/global_widgets/layout_choice_sheet.dart';

/// How the lead form is laid out. Every layout can do the same things; each
/// user picks one, and it is kept on the phone.
enum CrmLeadLayout {
  callCard(
    'Call card',
    'Next follow-up, last note and a big Call button. After a call, one '
        'question at a time.',
  ),
  tabs(
    'Tabs and dock',
    'Details, Activity, Notes and Tasks as tabs, with the contact buttons at '
        'the bottom.',
  ),
  timeline(
    'One timeline',
    'Follow-ups and history in one list, with details folded away.',
  );

  const CrmLeadLayout(this.label, this.description);

  final String label;
  final String description;

  static String get _user =>
      Get.find<AuthenticationController>().currentUser.value?.id ?? '';

  /// The signed-in user's choice.
  static CrmLeadLayout get saved {
    final name = Get.find<StorageService>().getCrmLeadLayout(_user);
    return values.asNameMap()[name] ?? callCard;
  }

  static Future<void> _save(CrmLeadLayout layout) async {
    // An open form changes at once, wherever the choice was made.
    if (Get.isRegistered<CrmLeadFormController>()) {
      Get.find<CrmLeadFormController>().useLayout(layout);
    }
    await Get.find<StorageService>().saveCrmLeadLayout(_user, layout.name);
  }

  static List<Widget> _sketch(CrmLeadLayout layout, AppScheme scheme) {
    const box = LayoutSketch.box;
    final line = scheme.border;
    return switch (layout) {
      CrmLeadLayout.callCard => [
        box(16, line),
        box(12, line),
        const Spacer(),
        box(14, scheme.primary),
      ],
      CrmLeadLayout.tabs => [
        Row(
          children: [
            for (var tab = 0; tab < 4; tab++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: box(3, tab == 0 ? scheme.primary : line),
                ),
              ),
          ],
        ),
        box(28, line),
        const Spacer(),
        Row(
          children: [
            for (var button = 0; button < 4; button++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: box(7, button == 3 ? scheme.primary : line),
                ),
              ),
          ],
        ),
      ],
      CrmLeadLayout.timeline => [
        for (final width in const [36.0, 28.0, 34.0, 24.0])
          Row(
            children: [
              box(5, scheme.primary, width: 5),
              const SizedBox(width: 3),
              box(5, line, width: width),
            ],
          ),
        const Spacer(),
        box(7, line),
      ],
    };
  }
}

/// Lets the user pick a layout; returns the one in use afterwards.
Future<CrmLeadLayout> chooseCrmLeadLayout() async {
  final picked = await showLayoutChoice(
    title: 'Lead screen layout',
    current: CrmLeadLayout.saved,
    choices: [
      for (final layout in CrmLeadLayout.values)
        LayoutChoice(
          value: layout,
          label: layout.label,
          description: layout.description,
          sketch: (scheme) => CrmLeadLayout._sketch(layout, scheme),
        ),
    ],
  );
  if (picked != null) await CrmLeadLayout._save(picked);
  return CrmLeadLayout.saved;
}
