import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/pos_upload_model.dart';
import 'package:multimax/app/modules/global_widgets/list_header_accessibility.dart';
import 'package:multimax/app/modules/global_widgets/selectable_filter_chip.dart';
import 'package:multimax/app/modules/global_widgets/status_pill.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_controller.dart';
import 'package:multimax/app/modules/pos_upload/pos_upload_open_age.dart';

/// One-tap status facet rendered above the POS Upload list: an 'All' chip
/// plus one chip per [PosUpload.statuses] entry (built-in statuses plus any the server workflow adds), each carrying its
/// status-ramp dot so the row reads at a glance. Tapping a status applies
/// it as the list's status filter, tapping it again (or 'All') clears it;
/// other active filters are preserved. Stays in sync with the filter
/// bottom sheet and card-pill taps because all three write through the
/// controller's `activeFilters['status']`.
///
/// It starts with the "Open > N days" quick filter (open uploads older than
/// N days, oldest first), which combines with the status chips.
class PosUploadStatusFilterBar extends StatelessWidget {
  const PosUploadStatusFilterBar({super.key});

  @override
  Widget build(BuildContext context) {
    final PosUploadController controller = Get.find();
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: SizedBox(
        height: choiceTargetHeight(context, [
          PosUploadOpenAge.label(PosUploadOpenAge.defaultDays),
          'All',
          ...PosUpload.statuses,
        ]),
        child: Obx(() {
          final active = controller.activeFilters['status'] as String?;
          final openAgeDays = controller.openAgeDays;
          // '' is the open-too-long chip, null 'All'.
          final items = <String?>['', null, ...PosUpload.statuses];
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, i) {
              final status = items[i];
              if (status == '') {
                final days = openAgeDays ?? PosUploadOpenAge.defaultDays;
                return Align(
                  alignment: Alignment.center,
                  child: SelectableFilterChip(
                    key: const ValueKey('open-age-chip'),
                    label: PosUploadOpenAge.label(days),
                    semanticLabel: 'Open longer than $days days',
                    selected: openAgeDays != null,
                    onSelected: (_) => controller.toggleOpenAge(),
                  ),
                );
              }
              return Align(
                alignment: Alignment.center,
                child: status == null
                    ? SelectableFilterChip(
                        label: 'All',
                        selected: active == null,
                        onSelected: (_) {
                          if (active != null) controller.removeFilter('status');
                        },
                      )
                    : SelectableFilterChip(
                        label: status,
                        dotColor: StatusPill.posUploadDotColor(status),
                        selected: active == status,
                        onSelected: (_) =>
                            controller.toggleStatusFilter(status),
                      ),
              );
            },
          );
        }),
      ),
    );
  }
}
