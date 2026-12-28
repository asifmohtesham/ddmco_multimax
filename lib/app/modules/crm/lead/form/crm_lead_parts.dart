import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/models/crm_lead.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/services/permission_service.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_form_controller.dart';
import 'package:multimax/app/modules/crm/lead/form/crm_lead_layout.dart';
import 'package:multimax/app/modules/crm/widgets/crm_follow_up.dart';
import 'package:multimax/app/modules/crm/widgets/crm_outcome_form.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_pill.dart';
import 'package:multimax/app/modules/global_widgets/async_action_buttons.dart';
import 'package:multimax/app/modules/global_widgets/doctype_guard.dart';
import 'package:multimax/app/modules/global_widgets/form_bottom_dock.dart';
import 'package:multimax/app/modules/global_widgets/form_empty_state.dart';

/// Pieces that the lead layouts share.

bool _may(String doctype, String permType) =>
    Get.find<PermissionService>().hasAccess(doctype, permType: permType) ??
    false;

/// The stage and the owner; tapping one changes it.
class CrmLeadHead extends StatelessWidget {
  const CrmLeadHead({super.key, required this.form, required this.lead});

  final CrmLeadFormController form;
  final CrmLead lead;

  @override
  Widget build(BuildContext context) => Obx(() {
    final canWrite = _may(CrmProvider.lead, 'write');
    final status = lead.status;
    final owner = lead.leadOwner;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          _button(
            context,
            tooltip: 'Change stage',
            busy: form.isChangingStage.value,
            onTap: canWrite ? form.chooseStage : null,
            child: CrmStagePill(
              label: status.isEmpty ? 'No stage' : status,
              color: form.stageOf(status)?.color ?? '',
            ),
          ),
          _button(
            context,
            tooltip: 'Reassign',
            busy: form.isReassigning.value,
            onTap: canWrite ? form.chooseOwner : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.person_outline,
                  size: 20,
                  color: context.scheme.textMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    owner.isEmpty ? 'Nobody' : form.personLabel(owner),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  });

  /// [child] with an arrow, or as it is when it cannot be changed.
  Widget _button(
    BuildContext context, {
    required String tooltip,
    required bool busy,
    required VoidCallback? onTap,
    required Widget child,
  }) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: child),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (onTap != null)
            Icon(
              Icons.arrow_drop_down,
              size: 22,
              color: context.scheme.textMuted,
            ),
        ],
      ),
    );
    return onTap == null
        ? row
        : Tooltip(
            message: tooltip,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: busy ? null : onTap,
              child: row,
            ),
          );
  }
}

/// Says that the lead became a deal or was lost, with the way on from there.
class CrmLeadOutcomeBanner extends StatelessWidget {
  const CrmLeadOutcomeBanner({
    super.key,
    required this.form,
    required this.lead,
  });

  final CrmLeadFormController form;
  final CrmLead lead;

  @override
  Widget build(BuildContext context) => Obx(() {
    // Read first: the stages may arrive after the lead.
    final isLost = form.isLost;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (lead.converted) {
      return _card(
        icon: Icons.handshake_outlined,
        color: isDark ? AppColors.green300 : AppColors.green700,
        text: 'This lead became a deal',
        action: DocTypeGuard(
          doctype: CrmProvider.deal,
          child: AsyncFilledButton(
            busy: form.isOpeningDeal,
            onPressed: form.openDeal,
            icon: const Icon(Icons.handshake_outlined),
            label: 'Open deal',
            loadingLabel: 'Opening',
          ),
        ),
      );
    }
    if (!isLost) return const SizedBox.shrink();
    final reason = [
      if (lead.lostReason.isNotEmpty) lead.lostReason,
      if (lead.lostNotes.isNotEmpty) lead.lostNotes,
    ].join('. ');
    return _card(
      icon: Icons.cancel_outlined,
      color: isDark ? AppColors.red300 : AppColors.red700,
      text: 'Lost: ${reason.isEmpty ? 'no reason given' : reason}',
      action: DocTypeGuard(
        doctype: CrmProvider.lead,
        permType: 'write',
        child: Obx(
          () => OutlinedButton(
            onPressed: form.isChangingStage.value ? null : form.chooseStage,
            child: const Text('Reopen'),
          ),
        ),
      ),
    );
  });

  Widget _card({
    required IconData icon,
    required Color color,
    required String text,
    required Widget action,
  }) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(child: Text(text)),
            ],
          ),
          Align(alignment: AlignmentDirectional.centerEnd, child: action),
        ],
      ),
    ),
  );
}

/// The lead's history once it is read; before that, loading or what failed.
class CrmLeadHistory extends StatefulWidget {
  const CrmLeadHistory({super.key, required this.form, required this.builder});

  final CrmLeadFormController form;
  final Widget Function(BuildContext context) builder;

  @override
  State<CrmLeadHistory> createState() => _CrmLeadHistoryState();
}

class _CrmLeadHistoryState extends State<CrmLeadHistory> {
  @override
  void initState() {
    super.initState();
    widget.form.timeline.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final timeline = widget.form.timeline;
    if (timeline.isLoaded.value) return widget.builder(context);
    final error = timeline.loadError.value;
    return error == null
        ? const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        : FormEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'History, notes and tasks could not be read',
            message: error,
            action: OutlinedButton(
              onPressed: timeline.retry,
              child: const Text('Retry'),
            ),
          );
  });
}

class CrmLeadNextFollowUp extends StatelessWidget {
  const CrmLeadNextFollowUp({super.key, required this.form});

  final CrmLeadFormController form;

  @override
  Widget build(BuildContext context) => CrmNextFollowUpCard(
    timeline: form.timeline,
    title: form.followUpTitle,
    me: form.me,
    ownerLabel: form.personLabel,
  );
}

/// The call or chat being recorded on the page itself.
class CrmLeadInlineOutcome extends StatelessWidget {
  const CrmLeadInlineOutcome({super.key, required this.form});

  final CrmLeadFormController form;

  @override
  Widget build(BuildContext context) => Obx(() {
    final draft = form.draft.value;
    if (draft == null) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: CrmOutcomeForm(
          draft: draft,
          onSaved: () => form.outcomeSaved(draft),
          onDrop: form.dropDraft,
          assignee: form.assigneeRow(draft),
        ),
      ),
    );
  });
}

/// Cancel and Save, while the lead is written or edited.
class CrmLeadSaveDock extends StatelessWidget {
  const CrmLeadSaveDock({super.key, required this.form});

  final CrmLeadFormController form;

  @override
  Widget build(BuildContext context) => FormBottomDock(
    child: Row(
      children: [
        Expanded(
          child: Obx(
            () => OutlinedButton(
              onPressed: form.isSaving.value ? null : form.cancelEdit,
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              child: const Text('Cancel'),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: AsyncFilledButton(
            busy: form.isSaving,
            onPressed: form.save,
            icon: const Icon(Icons.check),
            label: 'Save',
            loadingLabel: 'Saving',
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          ),
        ),
      ],
    ),
  );
}

/// Calls the lead, or offers to add the number that is missing.
class CrmLeadCallButton extends StatelessWidget {
  const CrmLeadCallButton({
    super.key,
    required this.form,
    required this.lead,
    this.label = 'Call',
    this.height = 48,
  });

  final CrmLeadFormController form;
  final CrmLead lead;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) => Obx(() {
    final canWrite = _may(CrmProvider.lead, 'write');
    final target = form.contactTarget(lead);
    final size = Size(0, height);
    if (target.dialable.isEmpty && canWrite) {
      return OutlinedButton(
        onPressed: form.edit,
        style: OutlinedButton.styleFrom(minimumSize: size),
        child: const Text('Add number', textAlign: TextAlign.center),
      );
    }
    return FilledButton.icon(
      onPressed: target.dialable.isEmpty
          ? null
          : () => form.contact.call(target),
      style: FilledButton.styleFrom(minimumSize: size),
      icon: const Icon(Icons.call),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  });
}

/// What to do on a tap on WhatsApp, or null when the number does not allow it.
VoidCallback? crmLeadWhatsapp(CrmLeadFormController form, CrmLead lead) {
  final target = form.contactTarget(lead);
  return whatsappNumber(target.number) == null
      ? null
      : () => form.contact.whatsapp(target);
}

/// What is needed less often: owner, deal and the layout itself.
class CrmLeadMenu extends StatelessWidget {
  const CrmLeadMenu({super.key, required this.form});

  final CrmLeadFormController form;

  @override
  Widget build(BuildContext context) => Obx(() {
    // A call being recorded and unsaved changes come first.
    if (form.draft.value != null || form.isEditable) return const SizedBox.shrink();
    if (form.isConverting.value || form.isOpeningDeal.value) {
      return Padding(
        padding: const EdgeInsets.all(15),
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            // The header is filled with the primary colour.
            color: IconTheme.of(context).color,
          ),
        ),
      );
    }
    // Asked here, so that the answers are in before the menu opens.
    final canWrite = _may(CrmProvider.lead, 'write');
    final canConvert = _may(CrmProvider.deal, 'create');
    final canReadDeal = _may(CrmProvider.deal, 'read');
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More',
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (canWrite)
          _item(Icons.person_search_outlined, 'Reassign', form.chooseOwner),
        if (form.canConvert && canConvert)
          _item(
            Icons.handshake_outlined,
            'Convert to deal',
            form.confirmConvert,
          ),
        if (form.hasDeal && canReadDeal)
          _item(Icons.handshake_outlined, 'Open deal', form.openDeal),
        _item(
          Icons.dashboard_customize_outlined,
          'Change layout',
          chooseCrmLeadLayout,
        ),
      ],
    );
  });

  static PopupMenuItem<VoidCallback> _item(
    IconData icon,
    String label,
    VoidCallback action,
  ) => PopupMenuItem(
    value: action,
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Flexible(child: Text(label)),
      ],
    ),
  );
}
