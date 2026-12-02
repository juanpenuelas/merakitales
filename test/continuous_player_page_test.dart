import 'dart:async';
import 'dart:math';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/backend/backend.dart';
import 'package:merakitales/pages/continuous_player/continuous_player_page.dart';
import 'package:video_player/video_player.dart';

class FakeController extends ValueNotifier<VideoPlayerValue>
    implements VideoPlayerController {
  FakeController({this.gate, this.falla = false})
      : super(const VideoPlayerValue(duration: Duration.zero));

  final Completer<void>? gate;
  final bool falla;
  bool disposed = false;
  int plays = 0;
  Duration? buscado;

  @override
  int get playerId => -1;

  @override
  Future<void> initialize() async {
    await gate?.future;
    if (falla) throw PlatformException(code: 'sin conexión');
    if (disposed) return;
    value = value.copyWith(
      duration: const Duration(minutes: 3),
      size: const Size(1280, 720),
      isInitialized: true,
    );
  }

  @override
  Future<void> play() async {
    plays++;
    value = value.copyWith(isPlaying: true, isCompleted: false);
  }

  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);

  @override
  Future<void> seekTo(Duration position) async {
    buscado = position;
    value = value.copyWith(position: position, isCompleted: false);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    super.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late List<FakeController> creados;
  late List<Uri> urls;
  late List<MethodCall> sistema;
  late FakeController Function() fabrica;
  late DateTime reloj;

  setUp(() {
    creados = [];
    urls = [];
    sistema = [];
    fabrica = FakeController.new;
    reloj = DateTime(2026, 12, 2, 20);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      sistema.add(call);
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));

  List<TalesRecord> cuentos(int n) {
    final col = FakeFirebaseFirestore().collection('tales');
    return [
      for (var i = 1; i <= n; i++)
        TalesRecord.getDocumentFromData(
            {'name': 'Cuento $i', 'video_url': 'https://v/$i.mp4'},
            col.doc('t$i')),
    ];
  }

  Future<void> abrir(WidgetTester tester,
      {Duration limit = const Duration(hours: 1)}) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: false), // como la app
      home: const SizedBox(),
    ));
    tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(
            builder: (_) => ContinuousPlayerPage(
              tales: cuentos(3),
              limit: limit,
              isSpanish: true,
              createController: (url) {
                final c = fabrica();
                creados.add(c);
                urls.add(url);
                return c;
              },
              now: () => reloj,
              random: Random(1),
            ),
          ),
        );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  // Cierra la página para que no queden temporizadores.
  Future<void> cerrar(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  Future<void> completar(WidgetTester tester, FakeController c) async {
    c.value = c.value.copyWith(isCompleted: true);
    await tester.pump();
    await tester.pump();
  }

  void hasta30s(FakeController c) => c.value = c.value
      .copyWith(position: c.value.duration - const Duration(seconds: 30));

  List<dynamic> orientaciones() => sistema
      .where((c) => c.method == 'SystemChrome.setPreferredOrientations')
      .map((c) => c.arguments)
      .toList();

  testWidgets('empieza a sonar el primero', (tester) async {
    await abrir(tester);
    expect(creados, hasLength(1));
    expect(creados.single.plays, 1);
    // El título que se ve es el del cuento cuyo vídeo suena.
    final n = RegExp(r'(\d+)\.mp4').firstMatch('${urls.single}')!.group(1);
    expect(find.text('Cuento $n'), findsOneWidget);
    expect(orientaciones().last, [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);
    await cerrar(tester);
  });

  testWidgets('prepara el siguiente a 30 s del final', (tester) async {
    await abrir(tester);
    hasta30s(creados.single);
    await tester.pump();
    expect(creados, hasLength(2));
    expect(creados[1].value.isInitialized, isTrue);
    expect(creados[1].plays, 0);
    expect(urls[1], isNot(urls[0]));
    await cerrar(tester);
  });

  testWidgets('al terminar pasa al siguiente', (tester) async {
    await abrir(tester);
    hasta30s(creados.first);
    await tester.pump();
    await completar(tester, creados.first);
    expect(creados, hasLength(2));
    expect(creados[1].plays, 1);
    expect(creados[0].disposed, isTrue);
    await cerrar(tester);
  });

  testWidgets('un fallo pasa al siguiente y tres muestran Reintentar',
      (tester) async {
    fabrica = () => FakeController(falla: true);
    await abrir(tester);
    expect(creados, hasLength(3));
    expect(creados.every((c) => c.disposed), isTrue);
    expect(find.text('Reintentar'), findsOneWidget);

    fabrica = FakeController.new;
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    await tester.pump();
    expect(creados, hasLength(4));
    expect(creados.last.plays, 1);
    expect(find.text('Reintentar'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('parado 20 s cuenta como fallo', (tester) async {
    await abrir(tester);
    final c = creados.single;
    c.value = c.value.copyWith(isBuffering: true, isPlaying: true);
    await tester.pump(const Duration(seconds: 19));
    expect(creados, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(c.disposed, isTrue);
    expect(creados, hasLength(2));
    expect(creados[1].plays, 1);
    await cerrar(tester);
  });

  testWidgets('con el tiempo cumplido, termina el cuento y para',
      (tester) async {
    await abrir(tester, limit: const Duration(minutes: 30));
    reloj = reloj.add(const Duration(minutes: 31));
    await tester.pump();
    final c = creados.single;
    expect(c.disposed, isFalse);
    expect(c.value.isPlaying, isTrue);
    expect(find.text('¡Hasta la próxima!'), findsNothing);

    hasta30s(c);
    await tester.pump();
    await completar(tester, c);
    expect(find.text('¡Hasta la próxima!'), findsOneWidget);
    expect(creados, hasLength(1));
    expect(c.disposed, isTrue);
    await cerrar(tester);
  });

  testWidgets('siguiente con el tiempo cumplido lleva al final',
      (tester) async {
    await abrir(tester, limit: const Duration(minutes: 30));
    reloj = reloj.add(const Duration(minutes: 31));
    await tester.tap(find.byTooltip('Siguiente'));
    await tester.pump();
    expect(find.text('¡Hasta la próxima!'), findsOneWidget);
    expect(creados, hasLength(1));
    expect(creados.single.disposed, isTrue);
    await cerrar(tester);
  });

  for (final primero in [true, false]) {
    testWidgets(
        'anterior con el tiempo cumplido lleva al final (primero: $primero)',
        (tester) async {
      await abrir(tester, limit: const Duration(minutes: 30));
      if (!primero) {
        await tester.tap(find.byTooltip('Siguiente'));
        await tester.pump();
        await tester.pump();
      }
      final antes = creados.length;
      reloj = reloj.add(const Duration(minutes: 31));
      await tester.tap(find.byTooltip('Anterior'));
      await tester.pump();
      await tester.pump();
      expect(find.text('¡Hasta la próxima!'), findsOneWidget);
      expect(creados, hasLength(antes));
      expect(creados.last.buscado, isNull);
      expect(creados.every((c) => c.disposed), isTrue);
      await cerrar(tester);
    });
  }

  testWidgets('reintentar con el tiempo cumplido lleva al final',
      (tester) async {
    final gate = Completer<void>();
    final cola = [
      FakeController(falla: true),
      FakeController(falla: true),
      FakeController(gate: gate),
    ];
    fabrica = () => cola.removeAt(0);
    await abrir(tester, limit: const Duration(minutes: 30));
    // El tercero suena cargando (no pone a cero los fallos) hasta el límite.
    final c = creados.last;
    c.value = c.value.copyWith(isBuffering: true);
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(c.value.isPlaying, isTrue);
    reloj = reloj.add(const Duration(minutes: 31));
    c.value = const VideoPlayerValue.erroneous('sin conexión');
    await tester.pump();
    await tester.pump();
    expect(find.text('Reintentar'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    await tester.pump();
    expect(find.text('¡Hasta la próxima!'), findsOneWidget);
    expect(creados, hasLength(3));
    await cerrar(tester);
  });

  testWidgets('siguiente pulsado 3 veces seguidas', (tester) async {
    await abrir(tester);
    hasta30s(creados.single);
    await tester.pump();
    expect(creados, hasLength(2)); // hay uno preparado
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Siguiente'));
    }
    await tester.pump();
    await tester.pump();
    final vivos = creados.where((c) => !c.disposed).toList();
    expect(vivos.where((c) => c.value.isPlaying), hasLength(1));
    expect(vivos.where((c) => !c.value.isPlaying).length, lessThanOrEqualTo(1));
    expect(creados.last.plays, 1);
    await cerrar(tester);
  });

  testWidgets('segundo plano pausa y para el reloj', (tester) async {
    await abrir(tester, limit: const Duration(minutes: 30));
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    final c = creados.single;
    expect(c.value.isPlaying, isFalse);
    reloj = reloj.add(const Duration(minutes: 31)); // en segundo plano
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(c.value.isPlaying, isFalse);

    // Se liberó en segundo plano: ▶ carga de nuevo el mismo cuento.
    await tester.tap(find.byTooltip('Reproducir'));
    await tester.pump();
    await tester.pump();
    expect(creados, hasLength(2));
    expect(creados[1].value.isPlaying, isTrue);
    await completar(tester, creados[1]);
    // Esos 31 min no cuentan: empieza el siguiente.
    expect(find.text('¡Hasta la próxima!'), findsNothing);
    expect(creados, hasLength(3));
    expect(creados[2].plays, 1);
    await cerrar(tester);
  });

  testWidgets('en segundo plano deja de descargar el que aún carga',
      (tester) async {
    fabrica = () => FakeController(gate: Completer<void>()); // no termina
    await abrir(tester);
    final c = creados.single;
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(c.disposed, isTrue);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump(const Duration(seconds: 30));
    expect(creados, hasLength(1));
    expect(creados.where((c) => c.value.isPlaying), isEmpty);

    fabrica = FakeController.new;
    await tester.tap(find.byTooltip('Reproducir'));
    await tester.pump();
    await tester.pump();
    expect(creados, hasLength(2));
    expect(urls[1], urls[0]); // el mismo cuento
    expect(creados[1].plays, 1);
    await cerrar(tester);
  });

  Future<void> aSegundoPlano(WidgetTester tester) async {
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  }

  Future<void> aPrimerPlano(WidgetTester tester) async {
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
  }

  testWidgets('en segundo plano libera el cargado y el preparado',
      (tester) async {
    await abrir(tester);
    hasta30s(creados.single); // prepara el siguiente
    await tester.pump();
    expect(creados, hasLength(2));
    await aSegundoPlano(tester);
    expect(creados.every((c) => c.disposed), isTrue);
    await tester.pump(const Duration(seconds: 30));
    expect(creados, hasLength(2)); // nada nuevo
    await aPrimerPlano(tester);
    expect(creados, hasLength(2));
    expect(find.byTooltip('Reproducir'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('▶ tras segundo plano recarga el mismo cuento donde iba',
      (tester) async {
    await abrir(tester);
    creados.single.value =
        creados.single.value.copyWith(position: const Duration(seconds: 42));
    await aSegundoPlano(tester);
    await aPrimerPlano(tester);
    await tester.tap(find.byTooltip('Reproducir'));
    await tester.pump();
    await tester.pump();
    expect(creados, hasLength(2));
    expect(urls[1], urls[0]);
    expect(creados[1].buscado, const Duration(seconds: 42));
    expect(creados[1].plays, 1);
    await cerrar(tester);
  });

  testWidgets('Anterior tras segundo plano, en el primero, carga desde cero',
      (tester) async {
    await abrir(tester);
    creados.single.value =
        creados.single.value.copyWith(position: const Duration(seconds: 42));
    await aSegundoPlano(tester);
    await aPrimerPlano(tester);
    await tester.tap(find.byTooltip('Anterior'));
    await tester.pump();
    await tester.pump();
    expect(creados, hasLength(2));
    expect(urls[1], urls[0]);
    expect(creados[1].buscado, isNull);
    expect(creados[1].plays, 1);
    await cerrar(tester);
  });

  testWidgets('abierto en horizontal no pasa por la vertical', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 400);
    addTearDown(tester.view.reset);
    await abrir(tester);
    await tester.tap(find.text('Salir'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(orientaciones(), isNotEmpty);
    expect(orientaciones(),
        isNot(contains(equals(['DeviceOrientation.portraitUp']))));
    expect(orientaciones().last, isEmpty);
  });

  testWidgets('al salir se libera todo', (tester) async {
    final avisos = <Object?>[];
    const canal = MethodChannel('merakitales/screen');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal,
        (call) async {
      avisos.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null));
    // Se abre en vertical, como un móvil.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);

    await abrir(tester);
    hasta30s(creados.single);
    await tester.pump();
    expect(creados, hasLength(2));
    expect(avisos.last, isTrue);
    sistema.clear();

    await tester.tap(find.text('Salir'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ContinuousPlayerPage), findsNothing);
    expect(creados.every((c) => c.disposed), isTrue);
    expect(avisos.last, isFalse);
    expect(orientaciones(), [
      ['DeviceOrientation.portraitUp'],
      [],
    ]);
    // Vuelven las barras del sistema.
    expect(
        sistema.where(
            (c) => c.method == 'SystemChrome.setEnabledSystemUIOverlays'),
        isNotEmpty);
  });
}
