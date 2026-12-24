import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/models/crm_activity.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:multimax/app/modules/crm/widgets/crm_form_tab.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';

/// A form tab fed by the record's timeline: reads it when first opened and
/// shows loading and failure the same way everywhere.
class CrmTimelineTab extends StatefulWidget {
  const CrmTimelineTab({
    super.key,
    required this.timeline,
    required this.builder,
  });

  final CrmTimelineController timeline;
  final List<Widget> Function(BuildContext context, CrmTimeline timeline)
  builder;

  @override
  State<CrmTimelineTab> createState() => _CrmTimelineTabState();
}

class _CrmTimelineTabState extends State<CrmTimelineTab> {
  @override
  void initState() {
    super.initState();
    widget.timeline.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final data = widget.timeline.timeline.value;
    final error = widget.timeline.loadError.value;
    if (widget.timeline.isLoaded.value) {
      return CrmFormTab(children: widget.builder(context, data));
    }
    return CrmFormTab(
      children: [
        if (error == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          FormEmptyState(
            icon: Icons.cloud_off_outlined,
            message: error,
            action: OutlinedButton(
              onPressed: widget.timeline.retry,
              child: const Text('Retry'),
            ),
          ),
      ],
    );
  });
}
