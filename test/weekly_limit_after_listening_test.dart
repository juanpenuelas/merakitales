import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/backend/backend.dart';
import 'package:merakitales/services/subscription_service.dart';
import 'package:merakitales/services/weekly_read_limit_service.dart';
import 'package:merakitales/tail_detail/tail_detail_widget.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> abrir(WidgetTester tester, Duration rato) async {
    SharedPreferences.setMockInitialValues({});
    // Las imágenes y las fuentes no se pueden descargar en las pruebas.
    final onError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.library != 'image resource service' &&
          !d.exceptionAsString().contains('overflowed')) {
        onError?.call(d);
      }
    };
    final tale = TalesRecord.getDocumentFromData({
      'name': 'El zorro',
      'specifications': 'Había una vez un zorro.',
      'lang': 'es',
      'tale_id': 43,
      'is_premium_tale': false,
      'image_url_640px': 'https://example.com/x.png',
      'video_url': 'https://example.com/v.mp4',
    }, FakeFirebaseFirestore().collection('tales').doc('x'));
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => PremiumProvider(),
      child: MaterialApp(home: TailDetailWidget(taleParameter: tale)),
    ));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(rato);
    await tester.pumpWidget(const SizedBox()); // sale del cuento
    await tester.pump(const Duration(minutes: 1));
    FlutterError.onError = onError;
  }

  testWidgets('curiosear un cuento no gasta cupo', (tester) async {
    await abrir(tester, const Duration(seconds: 20));
    expect(await WeeklyReadLimitService().readTaleIdsThisWeek(), isEmpty);
  });

  testWidgets('quedarse en el cuento sí gasta cupo', (tester) async {
    await abrir(tester, WeeklyReadLimitService.readAfter);
    expect(await WeeklyReadLimitService().readTaleIdsThisWeek(), [43]);
  });
}
