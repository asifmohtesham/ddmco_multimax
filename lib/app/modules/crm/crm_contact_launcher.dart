import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart' hide Response;
import 'package:intl/intl.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';
import 'package:multimax/app/modules/crm/crm_timeline_controller.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

/// Whom to contact, and the lead or deal it is about.
class ContactTarget {
  const ContactTarget({
    required this.doctype,
    required this.name,
    required this.number,
  });

  final String doctype;
  final String name;
  final String number;

  /// The number as the phone app takes it, or empty.
  String get dialable => number.replaceAll(RegExp(r'[^\d+*]'), '');
}

/// Opens the phone or WhatsApp and reports once when the user comes back.
/// The app cannot tell whether the call was made or answered; the user says.
class CrmContactLauncher with WidgetsBindingObserver {
  CrmContactLauncher({Future<bool> Function(Uri)? launch, this.onReturn})
    : _launch =
          launch ??
          ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  final Future<bool> Function(Uri) _launch;
  final void Function(CrmContactOutcome outcome)? onReturn;
  CrmContactOutcome? _pending;

  Future<void> call(ContactTarget target) => _open(
    target,
    Uri(scheme: 'tel', path: target.dialable),
    isCall: true,
    failure: 'Could not open the phone app',
  );

  Future<void> whatsapp(ContactTarget target) => _open(
    target,
    Uri.https('wa.me', whatsappNumber(target.number) ?? ''),
    isCall: false,
    failure: 'Could not open WhatsApp',
  );

  Future<void> _open(
    ContactTarget target,
    Uri uri, {
    required bool isCall,
    required String failure,
  }) async {
    dispose();
    final outcome = _pending = CrmContactOutcome(
      target: target,
      isCall: isCall,
      startedAt: DateTime.now(),
    );
    WidgetsBinding.instance.addObserver(this);
    var opened = false;
    try {
      opened = await _launch(uri);
    } catch (_) {
      // Some phones have no app for it; the message below covers that.
    }
    if (opened) return;
    if (identical(_pending, outcome)) dispose();
    AppNotification.error(failure);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final outcome = _pending;
    if (state != AppLifecycleState.resumed || outcome == null) return;
    dispose();
    onReturn?.call(outcome);
  }

  void dispose() {
    _pending = null;
    WidgetsBinding.instance.removeObserver(this);
  }
}

/// One contact the user may want to record.
class CrmContactOutcome {
  CrmContactOutcome({
    required this.target,
    required this.isCall,
    required this.startedAt,
  });

  /// What the server stores, by what the user reads.
  static const statuses = {
    'Completed': 'Answered',
    'No Answer': 'No answer',
    'Busy': 'Busy',
  };

  final ContactTarget target;
  final bool isCall;
  final DateTime startedAt;
  final isSaving = false.obs;

  /// Kept over retries, so that a call whose save went unanswered is not
  /// logged twice: the server refuses a second log with the same id.
  final _id = const Uuid().v4();
  bool _logSent = false;
  bool _logged = false;

  /// The outcome that is, or may be, in the call log. It stays: saving
  /// again sends no other log, so a new choice would only reach the note.
  final sentStatus = RxnString();

  /// Set once the note is filed, so that saving again does not file it twice.
  final isNoteSaved = false.obs;

  String get _me =>
      Get.find<AuthenticationController>().currentUser.value?.id ?? '';

  /// The user's number from ERP, or the one typed earlier on this phone.
  /// Empty when the user has to be asked.
  Future<String> ownNumber() async {
    final profile = Get.find<AuthenticationController>().currentUser.value;
    final known = profile?.mobileNo?.trim() ?? '';
    if (known.isNotEmpty) return known;
    final typed = Get.find<StorageService>().getCrmOwnNumber(_me) ?? '';
    if (typed.isNotEmpty) return typed;
    try {
      return (await Get.find<CrmProvider>().mobileOf(_me)).trim();
    } catch (_) {
      return '';
    }
  }

  /// Logs a call, and files [text] as a note. Every sales user can read every
  /// call log, so the text never goes there. Returns what went wrong, or null.
  Future<String?> save(
    CrmTimelineController timeline, {
    String status = 'Completed',
    required String text,
    String typedNumber = '',
  }) async {
    if (isSaving.value) return 'Still saving';
    final note = text.trim();
    if (!isCall && note.isEmpty) return 'Write something first';
    isSaving.value = true;
    final outcome = sentStatus.value ?? status;
    try {
      if (isCall && !_logged) {
        final typed = typedNumber.trim();
        final from = typed.isNotEmpty ? typed : await ownNumber();
        if (from.isEmpty) return 'Enter your phone number';
        final error = await _log(outcome, from);
        if (error != null) return error;
        _logged = true;
        if (typed.isNotEmpty) {
          await Get.find<StorageService>().saveCrmOwnNumber(_me, typed);
        }
      }
      if (note.isEmpty || isNoteSaved.value) {
        await timeline.refreshIfOpened();
        return null;
      }
      final error = await timeline.saveNote(
        title: isCall ? 'Call: ${statuses[outcome] ?? outcome}' : 'WhatsApp',
        text: note,
      );
      isNoteSaved.value = error == null;
      return error;
    } finally {
      isSaving.value = false;
    }
  }

  Future<String?> _log(String status, String from) async {
    final isRetry = _logSent;
    _logSent = true;
    try {
      await Get.find<CrmProvider>().create(CrmProvider.callLog, {
        'id': _id,
        'from': from,
        'to': target.number.trim(),
        'type': 'Outgoing',
        'status': status,
        'caller': _me,
        'start_time': DateFormat('yyyy-MM-dd HH:mm:ss').format(startedAt),
        'reference_doctype': target.doctype,
        'reference_docname': target.name,
      });
      sentStatus.value = status;
      return null;
    } catch (error) {
      final duplicate =
          error is DioException && error.response?.statusCode == 409;
      if (isRetry && duplicate) return null;
      if (crmMayBeDone(error)) sentStatus.value = status;
      return crmErrorText(error);
    }
  }
}
