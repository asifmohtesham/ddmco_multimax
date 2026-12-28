import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';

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
}

/// Lets the user pick a layout; returns the one in use afterwards.
Future<CrmLeadLayout> chooseCrmLeadLayout() async {
  final picked = await Get.bottomSheet<CrmLeadLayout>(
    SheetStatusBarGap(child: _LayoutSheet(current: CrmLeadLayout.saved)),
    isScrollControlled: true,
  );
  if (picked != null) await CrmLeadLayout._save(picked);
  return CrmLeadLayout.saved;
}

class _LayoutSheet extends StatelessWidget {
  const _LayoutSheet({required this.current});

  final CrmLeadLayout current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Lead screen layout', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Only for you, on this phone. All of them do the same things.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.scheme.textMuted,
                ),
              ),
              const SizedBox(height: 16),
              for (final layout in CrmLeadLayout.values)
                _option(context, layout),
            ],
          ),
        ),
      ),
    );
  }

  Widget _option(BuildContext context, CrmLeadLayout layout) {
    final scheme = context.scheme;
    final theme = Theme.of(context);
    final isCurrent = layout == current;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        selected: isCurrent,
        button: true,
        child: Material(
          color: scheme.fg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(
              color: isCurrent ? scheme.primary : scheme.border,
              width: isCurrent ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).pop(layout),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  _LayoutSketch(layout),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(layout.label, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          layout.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isCurrent
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: isCurrent ? scheme.primary : scheme.textSubtle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small drawing of the layout: header, content and buttons.
class _LayoutSketch extends StatelessWidget {
  const _LayoutSketch(this.layout);

  final CrmLeadLayout layout;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    Widget box(double height, Color color, {double width = double.infinity}) =>
        Container(
          height: height,
          width: width,
          margin: const EdgeInsets.only(bottom: 3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        );
    final line = scheme.border;
    final body = switch (layout) {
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
    return ExcludeSemantics(
      child: Container(
        width: 58,
        height: 84,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: scheme.border),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Column(
          children: [
            Container(height: 12, color: scheme.primary),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 1),
                child: Column(children: body),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
