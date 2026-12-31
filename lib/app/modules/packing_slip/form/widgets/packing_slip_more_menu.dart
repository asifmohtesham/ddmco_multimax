import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_form_controller.dart';
import 'package:multimax/app/modules/packing_slip/form/packing_slip_layout.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_cases_sheet.dart';
import 'package:multimax/app/modules/packing_slip/form/widgets/packing_slip_details_sheet.dart';

/// The form's ⋮ menu. Every layout can be changed from it; the rest is what
/// the layout does not show on the screen itself.
class PackingSlipMoreMenu extends GetView<PackingSlipFormController> {
  const PackingSlipMoreMenu({super.key, this.inTabs = false});

  /// In tabs the details have their own tab, and the cases are only here.
  final bool inTabs;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: 'More',
    icon: const Icon(Icons.more_vert),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      if (inTabs)
        _item(Icons.inventory_2_outlined, 'All cases', showPackingCases)
      else ...[
        controller.fieldLabels.value
            ? _item(
                Icons.label_off_outlined,
                'Hide field labels',
                controller.toggleFieldLabels,
              )
            : _item(
                Icons.label_outline,
                'Show field labels',
                controller.toggleFieldLabels,
              ),
        _item(Icons.info_outline, 'Details', showPackingSlipDetails),
      ],
      _item(
        Icons.dashboard_customize_outlined,
        'Change layout',
        choosePackingSlipLayout,
      ),
    ],
  );

  static PopupMenuItem<VoidCallback> _item(
    IconData icon,
    String label,
    VoidCallback action,
  ) => PopupMenuItem(
    value: action,
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: AppSpace.s3),
        Flexible(child: Text(label)),
      ],
    ),
  );
}
