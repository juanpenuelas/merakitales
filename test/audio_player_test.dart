import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/flutter_flow/flutter_flow_audio_player.dart';

/// Imita assets_audio_player en Android: al parar no queda reproductor, y la
/// velocidad solo se avisa a Flutter si hay uno.
class AndroidFalso {
  AndroidFalso(this.mensajero) {
    mensajero.setMockMethodCallHandler(_canal, _recibe);
  }

  static const _canal = MethodChannel('assets_audio_player');
  final TestDefaultBinaryMessenger mensajero;
  Completer<void>? espera;
  bool abierto = false;
  bool suena = false;
  double velocidad = 1;
  late String id;

  Future<void> avisa(String metodo, Object? valor) =>
      mensajero.handlePlatformMessage(
        'assets_audio_player/$id',
        const StandardMethodCodec().encodeMethodCall(MethodCall(metodo, valor)),
        (_) {},
      );

  Future<void> _pon(bool valor) {
    suena = valor;
    return avisa('player.isPlaying', valor);
  }

  Future<Object?> _recibe(MethodCall call) async {
    final args = call.arguments as Map;
    id = args['id'] as String;
    switch (call.method) {
      case 'open':
        await espera?.future;
        abierto = true;
        velocidad = args['playSpeed'] as double;
        await avisa('player.current', {'totalDurationMs': 180000.0});
        await avisa('player.position', 0);
        await avisa('player.playSpeed', velocidad);
        await _pon(args['autoStart'] as bool);
      case 'play':
        if (abierto) await _pon(true);
      case 'pause':
        if (abierto) await _pon(false);
      case 'stop':
        if (abierto) await _pon(false);
        abierto = false;
      case 'playSpeed':
        if (abierto) {
          velocidad = args['playSpeed'] as double;
          await avisa('player.playSpeed', velocidad);
        }
    }
    return null;
  }
}

void main() {
  late AndroidFalso android;

  Future<void> abre(WidgetTester tester) async {
    android = AndroidFalso(tester.binding.defaultBinaryMessenger);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: false), // como la app
      home: Scaffold(
        body: FlutterFlowAudioPlayer(
          audio: Audio.network('https://example.com/a.mp3'),
          titleTextStyle: const TextStyle(),
          playbackDurationTextStyle: const TextStyle(),
          fillColor: Colors.white,
          playbackButtonColor: Colors.black,
          activeTrackColor: Colors.black,
          elevation: 0,
          playInBackground: PlayInBackground.disabledPause,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> pulsa(WidgetTester tester) async {
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
  }

  testWidgets('la velocidad elegida al terminar vale al volver a reproducir',
      (tester) async {
    await abre(tester);
    await pulsa(tester);
    expect(android.suena, isTrue);
    await android.avisa('player.finished', true);
    await tester.pumpAndSettle();
    expect(android.abierto, isFalse);

    await tester.tap(find.text('2×'));
    await pulsa(tester);
    expect(android.suena, isTrue);
    expect(android.velocidad, 2);

    await pulsa(tester); // pausa
    expect(android.suena, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('si se cierra mientras se vuelve a abrir, no suena',
      (tester) async {
    await abre(tester);
    await pulsa(tester);
    await android.avisa('player.finished', true);
    await tester.pumpAndSettle();

    android.espera = Completer<void>();
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    await tester.tap(find.byType(IconButton)); // otro toque mientras abre
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    android.espera!.complete();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(android.suena, isFalse);
    expect(tester.takeException(), isNull);
  });
}
