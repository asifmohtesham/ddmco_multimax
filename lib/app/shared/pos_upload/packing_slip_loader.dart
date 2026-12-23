import 'package:get/get.dart';
import 'package:multimax/app/data/providers/packing_slip_provider.dart';

/// Keeps the Packing Slip rows of one Delivery Note for a form: one request
/// when the note is loaded, and another when a slip of it changes. Requests
/// never overlap: asking again while one runs repeats it once afterwards.
class PackingSlipLoader {
  PackingSlipLoader() {
    _worker = ever(PackingSlipProvider.changes, (change) {
      if (_note != null && change?.deliveryNote == _note) refresh();
    });
  }

  late final Worker _worker;

  /// Null until the first answer for the current note.
  final rows = Rxn<PackingSlipRows>();

  /// True only while there is nothing to show yet, not on a refresh.
  final isLoading = false.obs;

  String? _note;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;

  Future<void> load(String deliveryNote) {
    if (_note != deliveryNote) clear();
    _note = deliveryNote;
    return refresh();
  }

  /// Forgets the note, for a form that has none (any more).
  void clear() {
    _note = null;
    rows.value = null;
    isLoading.value = false;
  }

  Future<void> refresh() {
    if (_note == null || _disposed) return Future.value();
    isLoading.value = rows.value == null;
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _read().whenComplete(() => _running = null);
  }

  Future<void> _read() async {
    do {
      _again = false;
      final note = _note;
      if (note == null) return;
      final result = await Get.find<PackingSlipProvider>().getSlipRows(note);
      if (_disposed) return;
      if (note == _note) rows.value = result;
    } while (_again);
    isLoading.value = false;
  }

  void dispose() {
    _disposed = true;
    _worker.dispose();
  }
}
