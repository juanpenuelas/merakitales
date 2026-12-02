/// Reloj de la sesión: cuenta solo el tiempo que está sonando.
class PlaySession {
  PlaySession(this.limit, {DateTime Function() now = DateTime.now})
      : _now = now;

  final Duration limit;
  final DateTime Function() _now;
  Duration _acc = Duration.zero;
  DateTime? _since;

  void resume() => _since ??= _now();

  void pause() {
    final s = _since;
    if (s == null) return;
    _acc += _now().difference(s);
    _since = null;
  }

  Duration get played {
    final s = _since;
    return s == null ? _acc : _acc + _now().difference(s);
  }

  bool get timeUp => played >= limit;
}
