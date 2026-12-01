import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/backend/backend.dart';
import 'package:merakitales/components/tale_media.dart';
import 'package:merakitales/services/subscription_service.dart';
import 'package:merakitales/tail_detail/tail_detail_widget.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('al girar y volver, el cuento sigue por donde iba',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    // Las imágenes y las fuentes no se pueden descargar en las pruebas.
    final onError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.library != 'image resource service' &&
          !d.exceptionAsString().contains('overflowed')) {
        onError?.call(d);
      }
    };
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    final tale = TalesRecord.getDocumentFromData({
      'name': 'El zorro',
      'specifications': 'Había una vez un zorro que hablaba mucho. ' * 80,
      'lang': 'es',
      'tale_id': 43,
      'is_premium_tale': false,
      'image_url_640px': 'https://example.com/x.png',
      'video_url': 'https://example.com/v.mp4',
    }, FakeFirebaseFirestore().collection('tales').doc('x'));
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => PremiumProvider(),
      child: MaterialApp(
        theme: ThemeData(useMaterial3: false),
        home: TailDetailWidget(taleParameter: tale),
      ),
    ));
    await tester.pump(const Duration(seconds: 2));

    ScrollPosition posicion() =>
        Scrollable.of(tester.element(find.byType(TaleMedia))).position;
    final reproductor = tester.state(find.byType(TaleMedia));
    posicion().jumpTo(300);
    await tester.pump();

    // Como la pantalla completa: se gira con otra pantalla encima.
    final navegador = tester.state<NavigatorState>(find.byType(Navigator));
    navegador.push(PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => const SizedBox.expand(),
    ));
    await tester.pump();
    await tester.pump();
    tester.view.physicalSize = const Size(800, 400);
    await tester.pump(const Duration(seconds: 2));
    navegador.pop();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.state(find.byType(TaleMedia)), same(reproductor));
    expect(posicion().pixels, 0, reason: 'cada diseño guarda su posición');

    tester.view.physicalSize = const Size(400, 800);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.state(find.byType(TaleMedia)), same(reproductor));
    expect(posicion().pixels, 300);
    FlutterError.onError = onError;
  });
}
