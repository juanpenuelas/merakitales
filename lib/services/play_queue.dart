import 'dart:math';

/// Orden de reproducción continua: bolsa barajada sin repetir hasta agotar,
/// con historial para ir atrás y adelante.
class PlayQueue<T> {
  PlayQueue(List<T> items, {Random? random})
      : assert(items.isNotEmpty),
        _items = List.of(items),
        _random = random ?? Random() {
    _history.add(_draw());
  }

  final List<T> _items;
  final Random _random;
  final List<T> _bag = [];
  final List<T> _history = [];
  int _index = 0;
  T? _peek; // el que devolverá el próximo next(), ya sorteado
  bool _hasPeek = false;

  T get current => _history[_index];

  T get upcoming {
    if (_index < _history.length - 1) return _history[_index + 1];
    if (!_hasPeek) {
      _peek = _draw();
      _hasPeek = true;
    }
    return _peek as T;
  }

  T next() {
    final n = upcoming;
    if (_index == _history.length - 1) {
      // Solo aquí se consume el sorteo guardado.
      _history.add(n);
      _hasPeek = false;
      _peek = null;
    }
    _index++;
    return n;
  }

  T? previous() => _index == 0 ? null : _history[--_index];

  T _draw() {
    if (_bag.isEmpty) {
      _bag.addAll(_items..shuffle(_random));
      // Al empezar vuelta, el primero no puede ser el último que sonó.
      if (_bag.length > 1 && _history.isNotEmpty && _bag.last == _history.last) {
        final j = _random.nextInt(_bag.length - 1);
        final t = _bag[j];
        _bag[j] = _bag.last;
        _bag[_bag.length - 1] = t;
      }
    }
    return _bag.removeLast();
  }
}
