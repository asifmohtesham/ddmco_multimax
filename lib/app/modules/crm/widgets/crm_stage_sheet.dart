import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/core/widgets/sheet_status_bar_gap.dart';
import 'package:multimax/app/data/models/crm_status.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/widgets/crm_note_sheet.dart';
import 'package:multimax/app/modules/crm/widgets/crm_stage_pill.dart';
import 'package:multimax/app/modules/global_widgets/option_picker_sheet.dart';

class StageChoice {
  const StageChoice(this.stage, {this.lostReason, this.lostNotes});

  final CrmStatus stage;
  final String? lostReason;
  final String? lostNotes;
}

/// Lets the user pick a stage. A Lost one also asks why, because the server
/// refuses it without a reason. Null when nothing is to change.
Future<StageChoice?> showCrmStageSheet({
  required List<CrmStatus> stages,
  required String current,
  required Future<List<String>> Function() lostReasons,
}) => Get.bottomSheet<StageChoice>(
  SheetStatusBarGap(
    child: _StageSheet(
      stages: stages,
      current: current,
      lostReasons: lostReasons,
    ),
  ),
  isScrollControlled: true,
  // A swipe would close it without asking about typed text.
  enableDrag: false,
);

class _StageSheet extends StatefulWidget {
  const _StageSheet({
    required this.stages,
    required this.current,
    required this.lostReasons,
  });

  final List<CrmStatus> stages;
  final String current;
  final Future<List<String>> Function() lostReasons;

  @override
  State<_StageSheet> createState() => _StageSheetState();
}

class _StageSheetState extends State<_StageSheet> {
  final _notes = TextEditingController();

  /// The Lost stage being explained.
  CrmStatus? _lost;
  List<String>? _reasons;
  bool _reasonsFailed = false;
  String? _reason;
  String? _error;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _pick(CrmStatus stage) {
    if (stage.name == widget.current) {
      Navigator.of(context).pop();
    } else if (stage.isLost) {
      setState(() => _lost = stage);
      _loadReasons();
    } else {
      Navigator.of(context).pop(StageChoice(stage));
    }
  }

  Future<void> _loadReasons() async {
    setState(() => _reasonsFailed = false);
    List<String>? reasons;
    try {
      reasons = await widget.lostReasons();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _reasons = reasons;
      _reasonsFailed = reasons == null;
    });
  }

  void _confirm() {
    final problem = stageError(
      _lost!,
      lostReason: _reason,
      lostNotes: _notes.text,
    );
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.of(context).pop(
      StageChoice(_lost!, lostReason: _reason, lostNotes: _notes.text.trim()),
    );
  }

  Future<void> _close() async {
    if (_notes.text.trim().isNotEmpty && !await confirmDiscardCrmNote()) return;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _close();
    },
    child: _sheet(context),
  );

  Widget _sheet(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: OptionPickerSheetShell(
        title: _lost == null ? 'Change stage' : 'Why ${_lost!.name}?',
        mainAxisSize: MainAxisSize.min,
        child: Flexible(
          child: SingleChildScrollView(
            child: Material(
              type: MaterialType.transparency,
              child: _lost == null ? _stageList() : _whyLost(context),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _stageList() => Column(
    children: [
      for (final stage in widget.stages)
        ListTile(
          leading: Icon(
            Icons.circle,
            size: 12,
            color: crmStageRamp(stage.color).$1,
          ),
          title: Text(stage.name),
          trailing: stage.name == widget.current
              ? const Icon(Icons.check)
              : null,
          onTap: () => _pick(stage),
        ),
    ],
  );

  Widget _whyLost(BuildContext context) {
    final reasons = _reasons;
    if (reasons == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: _reasonsFailed
              ? [
                  const Text('Could not load the reasons'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _loadReasons,
                    child: const Text('Retry'),
                  ),
                ]
              : [const CircularProgressIndicator()],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final reason in reasons)
          ListTile(
            leading: Icon(
              reason == _reason
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
            title: Text(reason),
            selected: reason == _reason,
            onTap: () => setState(() {
              _reason = reason;
              _error = null;
            }),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _notes,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Note'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _confirm, child: Text('Set to ${_lost!.name}')),
      ],
    );
  }
}
