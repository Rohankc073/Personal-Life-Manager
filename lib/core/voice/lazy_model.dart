import 'dart:async';

/// Loads a heavy model on first use and frees it after [idle] (blueprint 4.5).
class LazyModel<T> {
  LazyModel({
    required this.load,
    required this.unload,
    this.idle = const Duration(seconds: 60),
  });

  final Future<T> Function() load;
  final Future<void> Function(T) unload;
  final Duration idle;

  Future<T>? _model;
  Timer? _timer;
  int _users = 0;

  Future<R> use<R>(Future<R> Function(T) action) async {
    _timer?.cancel();
    _users++;
    try {
      return await action(await (_model ??= load()));
    } catch (_) {
      // Do not cache a failed load.
      await _model?.then((_) {}, onError: (_) => _model = null);
      rethrow;
    } finally {
      if (--_users == 0) _timer = Timer(idle, dispose);
    }
  }

  Future<void> dispose() async {
    _timer?.cancel();
    final model = _model;
    _model = null;
    if (model != null) {
      try {
        await unload(await model);
      } catch (_) {
        // A failed or cancelled load has nothing to unload.
      }
    }
  }
}
