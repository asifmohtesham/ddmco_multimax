import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/frappe_socket.dart';
import 'package:multimax/app/data/services/storage_service.dart';
import 'package:multimax/app/modules/global_widgets/global_snackbar.dart';

mixin RealtimeSyncMixin on GetxController {
  late final FrappeSocket _frappeSocket = createFrappeSocket();
  Timer? _autoSaveTimer;
  // Tracks whether the socket has ever successfully connected during this
  // controller lifetime, so we can distinguish initial connect from reconnect.
  bool _realtimeEverConnected = false;

  final isRealtimeConnected = false.obs;
  final isRemoteSyncing     = false.obs;

  FrappeSocket createFrappeSocket() => FrappeSocket();

  String get realtimeDoctype;
  String get realtimeDocname;
  RxBool get isDirty;
  RxBool get isSaving;
  Future<void> saveDocument();
  Future<void> reloadDocument();

  /// Override to block background auto-save while the document must not be
  /// persisted yet (e.g. mandatory fields still empty). Defaults to always
  /// allowed so doctypes that don't override keep prior behaviour.
  bool get canAutoSave => true;

  void scheduleAutoSave() {
    final delay = Get.find<StorageService>().getAutoSaveDelay();
    _scheduleAutoSaveWithDuration(Duration(seconds: delay));
  }

  void _scheduleAutoSaveWithDuration(Duration duration) {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(duration, () async {
      if (!isClosed && isDirty.value && !isSaving.value && canAutoSave) {
        await saveDocument();
      }
    });
  }

  void scheduleAutoSaveForTest(Duration duration) =>
      _scheduleAutoSaveWithDuration(duration);

  Future<void> initRealtimeSync() async {
    if (realtimeDocname.isEmpty) return;
    try {
      final api    = Get.find<ApiProvider>();
      final cookie = await api.getSessionCookieHeader();
      _frappeSocket.connect(
        baseUrl:        api.baseUrl,
        cookieHeader:   cookie,
        doctype:        realtimeDoctype,
        docname:        realtimeDocname,
        onDocUpdate: () => _onRemoteUpdate(_frappeSocket.lastModified),
        onConnected: () {
          // On reconnect after a disconnect, reload immediately to pick up any
          // updates that arrived while the socket was offline — socket.io does
          // not queue missed events, so we must poll once on re-connect.
          final isReconnect = _realtimeEverConnected;
          _realtimeEverConnected = true;
          isRealtimeConnected.value = true;
          if (isReconnect) _onRemoteUpdate();
        },
        onDisconnected: () => isRealtimeConnected.value = false,
      );
    } catch (e, st) {
      if (kDebugMode) debugPrint('[RealtimeSync] initRealtimeSync error: $e\n$st');
    }
  }

  void disposeRealtimeSync() {
    _autoSaveTimer?.cancel();
    _frappeSocket.dispose();
    // The next connection may be for another document: not a reconnect.
    _realtimeEverConnected    = false;
    isRealtimeConnected.value = false;
    isRemoteSyncing.value     = false;
  }

  Future<void> startRealtimeSyncAfterCreate() => initRealtimeSync();

  /// Whether an update needs no reload, such as the form's own save, which the
  /// server reports to it as well. [modified] is that of the document in the
  /// update; null when unknown, also after a reconnect.
  Future<bool> skipRemoteUpdate(String? modified) async => false;

  Future<void> _onRemoteUpdate([String? modified]) async {
    if (isClosed) return;
    if (await skipRemoteUpdate(modified) || isClosed) return;
    _autoSaveTimer?.cancel();
    isRemoteSyncing.value = true;
    try {
      GlobalSnackbar.info(message: 'Document updated — saving and reloading…');
    } catch (_) {}
    if (isDirty.value && !isSaving.value) await saveDocument();
    await reloadDocument();
    isRemoteSyncing.value = false;
  }

  Future<void> triggerRemoteUpdateForTest([String? modified]) =>
      _onRemoteUpdate(modified);

  Future<void> triggerConnectedForTest() async {
    final isReconnect = _realtimeEverConnected;
    _realtimeEverConnected = true;
    isRealtimeConnected.value = true;
    if (isReconnect) await _onRemoteUpdate();
  }
}
