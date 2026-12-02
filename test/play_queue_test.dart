import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/services/play_queue.dart';

void main() {
  test('no repite hasta agotar', () {
    final q = PlayQueue([1, 2, 3, 4, 5], random: Random(1));
    final vistos = <int>{q.current};
    for (var i = 0; i < 4; i++) {
      vistos.add(q.next());
    }
    expect(vistos.length, 5);
  });

  test('nueva vuelta sin repetir el último', () {
    final q = PlayQueue([1, 2, 3], random: Random(1));
    var prev = q.current;
    for (var i = 0; i < 300; i++) {
      final n = q.next();
      expect(n, isNot(prev));
      prev = n;
    }
  });

  test('con 2 se alternan', () {
    final q = PlayQueue(['a', 'b'], random: Random(1));
    var prev = q.current;
    for (var i = 0; i < 10; i++) {
      final n = q.next();
      expect(n, isNot(prev));
      prev = n;
    }
  });

  test('con 1 se repite', () {
    expect(PlayQueue(['a'], random: Random(1)).next(), 'a');
  });

  test('upcoming no avanza', () {
    final q = PlayQueue([1, 2, 3, 4], random: Random(1));
    final cur = q.current;
    final up = q.upcoming;
    expect(q.upcoming, up);
    expect(q.current, cur);
    expect(q.next(), up);
  });

  test('anterior y siguiente recorren el historial', () {
    final q = PlayQueue([1, 2, 3, 4], random: Random(1));
    final first = q.current;
    final second = q.next();
    final third = q.next();
    expect(q.previous(), second);
    expect(q.upcoming, third);
    expect(q.next(), third);
    q.previous();
    q.previous();
    expect(q.current, first);
    expect(q.previous(), isNull);
  });

  test('upcoming guardado sobrevive a previous y next', () {
    final q = PlayQueue([1, 2, 3, 4], random: Random(1));
    final vistos = [q.current, q.next()];
    final up = q.upcoming;
    q.previous();
    expect(q.next(), vistos[1]);
    expect(q.next(), up);
    vistos.add(up);
    vistos.add(q.next());
    expect(vistos.toSet().length, 4);
  });
}
