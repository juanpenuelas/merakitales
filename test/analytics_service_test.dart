import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/services/analytics_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('el evento lleva días desde el primer arranque y solo parámetros permitidos',
      () async {
    SharedPreferences.setMockInitialValues({});
    final first = await AnalyticsService.payload('app_open', {},
        now: DateTime(2026, 12, 9, 23, 50));
    expect(first['n'], 'app_open');
    expect(first['d'], 0);
    expect(first['t'], isA<FieldValue>());
    expect(first['p'], anyOf('ios', 'android'));
    expect(first.keys, unorderedEquals(['n', 't', 'p', 'l', 'd', 'x']));

    final later = await AnalyticsService.payload(
      'purchase_fail',
      {
        'plan': 'annual',
        'cancel': true,
        'id': 43,
        'src': 'x' * 200,
        'email': 'a@b.c', // no permitido
        'plan2': 'y', // no permitido
        'media': 3.5, // tipo no permitido
      },
      now: DateTime(2026, 12, 12, 0, 10),
    );
    expect(later['d'], 3);
    final x = later['x'] as Map;
    expect(x.keys, unorderedEquals(['plan', 'cancel', 'id', 'src']));
    expect((x['src'] as String).length, 80);
  });

  test('log no falla aunque falle la escritura', () async {
    SharedPreferences.setMockInitialValues({});
    final written = <Map<String, Object?>>[];
    AnalyticsService.enabled = true;
    AnalyticsService.writer = (data) async {
      written.add(data);
      throw Exception('sin red');
    };
    addTearDown(() => AnalyticsService.enabled = false);

    AnalyticsService.log('tale_open', {'id': 1});
    AnalyticsService.log('tale_open', {'id': 2});
    await pumpEventQueue();
    // Un day_open por día, aunque haya varios eventos.
    expect(written.map((e) => e['n']).toList()..sort(),
        ['day_open', 'tale_open', 'tale_open']);
  });
}
