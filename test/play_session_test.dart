import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/services/play_session.dart';

void main() {
  var t = DateTime(2026);
  void adelanta(int min) => t = t.add(Duration(minutes: min));
  PlaySession nueva(int limite) =>
      PlaySession(Duration(minutes: limite), now: () => t);

  test('solo cuenta mientras suena', () {
    final s = nueva(60);
    s.resume();
    adelanta(10);
    s.pause();
    adelanta(50);
    s.resume();
    adelanta(5);
    expect(s.played, const Duration(minutes: 15));
  });

  test('timeUp al llegar al límite', () {
    final s = nueva(30);
    s.resume();
    adelanta(29);
    expect(s.timeUp, isFalse);
    adelanta(1);
    expect(s.timeUp, isTrue);
  });

  test('resume dos veces no cuenta doble', () {
    final s = nueva(60);
    s.resume();
    adelanta(5);
    s.resume();
    adelanta(5);
    expect(s.played, const Duration(minutes: 10));
  });
}
