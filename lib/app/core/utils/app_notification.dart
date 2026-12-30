import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/constants/app_theme.dart';
import 'package:multimax/app/data/utils/frappe_error.dart';

/// A context-safe notification utility that uses [ScaffoldMessenger]
/// instead of [Get.snackbar], eliminating LateInitializationError crashes
/// caused by GetX's SnackbarController overlay lifecycle.
///
/// All methods silently no-op when [Get.context] is null (e.g. during
/// background operations or after widget disposal).
abstract class AppNotification {
  /// Shows a green success snackbar.
  static void success(String message) =>
      _show(message, _successColor, Icons.check_circle_outline);

  /// Shows a red error snackbar.
  static void error(String message) =>
      _show(message, _errorColor, Icons.error_outline);

  /// Shows what went wrong in [error], anything caught from a server call.
  /// [action] says what failed ('Save failed') and is the title unless the
  /// server sent its own.
  static void failure(Object error, String action) {
    final reason = readFrappeError(error, action);
    _show(reason.message, _errorColor, Icons.error_outline,
        title: reason.title);
  }

  /// How long [message] must stay up to be read.
  static Duration readingTime(String message) =>
      Duration(seconds: (message.length / 15).ceil().clamp(3, 15));

  /// Shows an orange warning snackbar.
  static void warning(String message) =>
      _show(message, _warningColor, Icons.warning_amber_outlined);

  /// Shows a blue informational snackbar.
  static void info(String message) =>
      _show(message, _infoColor, Icons.info_outline);

  static OverlayEntry? _overSheet;

  /// Shows a red error at the top of the screen, above an open bottom sheet
  /// and the keyboard. A snackbar would be behind the sheet.
  static void overSheet(String message) {
    final overlay = Get.key.currentState?.overlay;
    if (overlay == null) return;
    _overSheet?.remove();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _OverSheetMessage(
        message,
        onDone: () {
          if (_overSheet != entry) return;
          _overSheet = null;
          entry.remove();
        },
      ),
    );
    _overSheet = entry;
    overlay.insert(entry);
  }

  /// Shows a blue informational snackbar with an action button (omitted when
  /// [onPressed] is null). Stays up longer so there is time to tap it.
  static void withAction(
    String message, {
    required String label,
    VoidCallback? onPressed,
  }) =>
      _show(message, _infoColor, Icons.notifications_active_outlined,
          action: onPressed == null
              ? null
              : SnackBarAction(
                  label: label,
                  textColor: Colors.white,
                  onPressed: onPressed,
                ),
          duration: const Duration(seconds: 8));

  static void _show(
    String message,
    Color bg,
    IconData icon, {
    String? title,
    SnackBarAction? action,
    Duration? duration,
  }) {
    final ctx = Get.context;
    if (ctx == null) return;
    final shownFor = duration ?? readingTime('${title ?? ''}$message');
    ScaffoldMessenger.of(ctx)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                // The scroll view would take the text out of the snack bar's
                // live region, so screen readers would not announce it.
                child: Semantics(
                  label: title == null ? message : '$title\n$message',
                  child: ExcludeSemantics(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(ctx).height * 0.4,
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (title != null) ...[
                              Text(
                                title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            Text(
                              message,
                              style: const TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: bg,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          action: action,
          duration: shownFor,
          showCloseIcon: action == null && shownFor.inSeconds > 5,
          closeIconColor: Colors.white,
          // Without this Flutter keeps a message with a button until it is
          // dismissed, over every screen that follows.
          persist: false,
        ),
      );
  }

  // x700 status-ramp fills (see AppColors): every one carries white text at
  // ≥4.9:1. The previous material shades failed — white-on-#F57C00 was 2.9:1.
  static const _successColor = AppColors.green700;
  static const _errorColor   = AppColors.red700;
  static const _warningColor = AppColors.orange700;
  static const _infoColor    = AppColors.blue700;
}

class _OverSheetMessage extends StatefulWidget {
  const _OverSheetMessage(this.message, {required this.onDone});

  final String message;
  final VoidCallback onDone;

  @override
  State<_OverSheetMessage> createState() => _OverSheetMessageState();
}

class _OverSheetMessageState extends State<_OverSheetMessage> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(
      AppNotification.readingTime(widget.message),
      widget.onDone,
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: SafeArea(
      minimum: const EdgeInsets.all(12),
      child: Semantics(
        liveRegion: true,
        child: Material(
          color: AppNotification._errorColor,
          elevation: 6,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: widget.onDone,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, color: Colors.white),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.message,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
