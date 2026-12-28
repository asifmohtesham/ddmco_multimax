import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/modules/crm/crm_edit_controller.dart';
import 'package:multimax/app/modules/crm/crm_outcome_draft.dart';

/// Who gets the next follow-up, for a lead that somebody else owns.
class CrmAssigneeRow extends StatelessWidget {
  CrmAssigneeRow({super.key, required this.form, required this.draft});

  final CrmEditController<dynamic> form;
  final CrmOutcomeDraft draft;
  final _isLoading = false.obs;

  @override
  Widget build(BuildContext context) => Obx(() {
    final user = draft.assignee.value;
    return Row(
      children: [
        Expanded(
          child: Text(
            'For ${user == form.me ? 'you' : form.ownerLabel(user)}',
            style: TextStyle(color: context.scheme.textMuted),
          ),
        ),
        TextButton(
          onPressed: _isLoading.value || draft.isSaving.value
              ? null
              : () => form.pickUser(
                  title: 'Assign to',
                  busy: _isLoading,
                  onPicked: (picked, _) => draft.assignee.value = picked,
                ),
          child: Text(_isLoading.value ? 'Loading' : 'Someone else'),
        ),
      ],
    );
  });
}
