import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/backend/backend.dart';
import 'package:merakitales/components/tale_video_player.dart';
import 'package:merakitales/flutter_flow/flutter_flow_util.dart'
    show routeObserver;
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
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);

  @override
  Future<void> seekTo(Duration position) async {
    buscado = position;
    value = value.copyWith(position: position);
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async =>
      value = value.copyWith(playbackSpeed: speed);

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
  late List<MethodCall> sistema;
  late FakeController Function() fabrica;

  setUp(() {
    creados = [];
    sistema = [];
    fabrica = FakeController.new;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      sistema.add(call);
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));

  Widget reproductor() => TaleVideoPlayer(
        url: 'https://example.com/v.mp4',
        posterUrl: '',
        isSpanish: true,
        createController: (_) {
          final c = fabrica();
          creados.add(c);
          return c;
        },
      );
  Widget app([Widget? child]) => MaterialApp(
        theme: ThemeData(useMaterial3: false), // como la app
        navigatorObservers: [routeObserver],
        home: Scaffold(
            body: SingleChildScrollView(child: child ?? reproductor())),
      );
  Future<void> reproducir(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Reproducir'));
    await tester.pump();
    await tester.pump();
  }

  List<dynamic> orientaciones() => sistema
      .where((c) => c.method == 'SystemChrome.setPreferredOrientations')
      .map((c) => c.arguments)
      .toList();

  testWidgets('no carga nada hasta pulsar Reproducir y empieza a 1×',
      (tester) async {
    await tester.pumpWidget(app());
    expect(creados, isEmpty);

    await reproducir(tester);
    expect(creados, hasLength(1));
    expect(creados.single.value.isPlaying, isTrue);
    expect(creados.single.value.playbackSpeed, 1.0);
  });

  testWidgets('el botón de Reproducir se ve sobre la portada', (tester) async {
    await tester.pumpWidget(app());
    final icono = tester.element(find.byIcon(Icons.play_arrow_rounded));
    expect(IconTheme.of(icono).color, Colors.white);
    final fondo = tester.widget<Material>(find
        .ancestor(
            of: find.byIcon(Icons.play_arrow_rounded),
            matching: find.byType(Material))
        .first);
    expect(fondo.color, const Color(0xFF2D5A3D));
  });

  testWidgets('dos toques seguidos cargan una sola vez', (tester) async {
    final gate = Completer<void>();
    fabrica = () => FakeController(gate: gate);
    await tester.pumpWidget(app());
    final boton = tester.getCenter(find.byTooltip('Reproducir'));
    await tester.tapAt(boton);
    await tester.tapAt(boton);
    await tester.pump();
    await tester.tapAt(boton);
    gate.complete();
    await tester.pump();
    await tester.pump();

    expect(creados, hasLength(1));
    expect(creados.single.plays, 1);
  });

  testWidgets('si no puede cargar, muestra Reintentar', (tester) async {
    fabrica = () => FakeController(falla: true);
    await reproducir(tester);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(creados.single.disposed, isTrue);

    fabrica = FakeController.new;
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    await tester.pump();
    expect(creados.last.value.isPlaying, isTrue);
    expect(find.text('Reintentar'), findsNothing);
  });

  testWidgets('si se corta, Reintentar conserva la posición y la velocidad',
      (tester) async {
    await reproducir(tester);
    await tester.tap(find.text('1,5×'));
    await creados.single.seekTo(const Duration(seconds: 60));
    await tester.pump();
    creados.single.value = const VideoPlayerValue.erroneous('sin conexión');
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    await tester.pump();
    expect(creados, hasLength(2));
    expect(creados.first.disposed, isTrue);
    expect(creados.last.buscado, const Duration(seconds: 60));
    expect(creados.last.value.playbackSpeed, 1.5);
    expect(creados.last.value.isPlaying, isTrue);
  });

  testWidgets('si desaparece mientras carga, no reproduce y lo libera',
      (tester) async {
    final gate = Completer<void>();
    fabrica = () => FakeController(gate: gate);
    await tester.pumpWidget(app());
    await tester.tap(find.byTooltip('Reproducir'));
    await tester.pump();
    await tester.pumpWidget(app(const SizedBox()));
    await tester.pump();
    gate.complete();
    await tester.pump();

    expect(creados.single.plays, 0);
    expect(creados.single.disposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final cargando in [false, true]) {
    testWidgets(
        'en segundo plano se pausa y no se reanuda solo (cargando: $cargando)',
        (tester) async {
      final gate = Completer<void>();
      if (!cargando) gate.complete();
      fabrica = () => FakeController(gate: gate);
      await reproducir(tester);

      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      if (cargando) gate.complete();
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump();
      await tester.pump();
      expect(creados.single.value.isInitialized, isTrue);
      expect(creados.single.value.isPlaying, isFalse);
    });
  }

  testWidgets('se pausa al abrir otra pantalla', (tester) async {
    await reproducir(tester);
    tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(builder: (_) => const Text('otra pantalla')));
    await tester.pumpAndSettle();
    expect(creados.single.value.isPlaying, isFalse);
  });

  testWidgets('pantalla completa: mismo vídeo, sin pausa, y volver lo restaura',
      (tester) async {
    await reproducir(tester);
    sistema.clear();
    await tester.tap(find.byTooltip('Pantalla completa'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(creados, hasLength(1));
    expect(creados.single.value.isPlaying, isTrue);
    expect(orientaciones().last, [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);

    await tester.binding.handlePopRoute(); // gesto o botón de volver
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Pantalla completa'), findsOneWidget);
    expect(orientaciones().last, isEmpty);
    expect(
        sistema.where((c) =>
            c.method == 'SystemChrome.setEnabledSystemUIOverlays' ||
            c.method == 'SystemChrome.setEnabledSystemUIMode'),
        isNotEmpty);
    expect(creados.single.disposed, isFalse);
    expect(creados.single.value.isPlaying, isTrue);
  });

  for (final vertical in [true, false]) {
    testWidgets(
        'al salir vuelve a la posición en la que estaba (vertical: $vertical)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize =
          vertical ? const Size(400, 800) : const Size(800, 400);
      addTearDown(tester.view.reset);
      await reproducir(tester);
      await tester.ensureVisible(find.byTooltip('Pantalla completa'));
      await tester.tap(find.byTooltip('Pantalla completa'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      // Sin fijar antes la vertical, el iPhone vuelve a girar al salir.
      expect(orientaciones(), [
        if (vertical) ['DeviceOrientation.portraitUp'],
        ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
      ]);
      tester.view.physicalSize = const Size(800, 400);
      await tester.pump();
      sistema.clear();

      await tester.tap(find.byTooltip('Salir de pantalla completa'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(orientaciones(), [
        if (vertical) ['DeviceOrientation.portraitUp'],
        [],
      ]);
    });
  }

  testWidgets('los controles a pantalla completa se ocultan y vuelven al tocar',
      (tester) async {
    await reproducir(tester);
    await tester.tap(find.byTooltip('Pantalla completa'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Salir de pantalla completa'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.byTooltip('Salir de pantalla completa'), findsNothing);

    await tester.tapAt(const Offset(400, 100));
    await tester.pump();
    expect(find.byTooltip('Salir de pantalla completa'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  // En iOS, video_player no avisa si la conexión se queda parada.
  testWidgets('si se queda cargando 20 segundos, muestra Reintentar',
      (tester) async {
    await reproducir(tester);
    final c = creados.single;
    await c.seekTo(const Duration(seconds: 60));
    c.value = c.value.copyWith(isBuffering: true);
    await tester.pump(const Duration(seconds: 19));
    expect(find.text('Reintentar'), findsNothing);
    c.value = c.value.copyWith(isBuffering: false); // ha vuelto la conexión
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Reintentar'), findsNothing);

    c.value = c.value.copyWith(isBuffering: true);
    c.value = c.value.copyWith(isPlaying: false); // Android avisa después
    await tester.pump(const Duration(seconds: 21));
    expect(c.disposed, isTrue);
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    await tester.pump();
    expect(creados.last.buscado, const Duration(seconds: 60));
    expect(creados.last.value.isPlaying, isTrue);
  });

  testWidgets('si no empieza a cargar en 20 segundos, muestra Reintentar',
      (tester) async {
    fabrica = () => FakeController(gate: Completer<void>());
    await reproducir(tester);
    await tester.pump(const Duration(seconds: 21));
    expect(find.text('Reintentar'), findsOneWidget);
    expect(creados.single.disposed, isTrue);
  });

  testWidgets('en segundo plano no cuenta como conexión parada',
      (tester) async {
    await reproducir(tester);
    final c = creados.single;
    c.value = c.value.copyWith(isBuffering: true);
    await tester.pump();
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Reintentar'), findsNothing);
  });

  testWidgets('la barra no desaparece mientras se arrastra', (tester) async {
    await reproducir(tester);
    await tester.tap(find.byTooltip('Pantalla completa'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final barra = tester.getRect(find.byType(Slider));
    final dedo = await tester.startGesture(barra.center);
    await dedo.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(Slider), findsOneWidget);
    await dedo.moveBy(const Offset(40, 0));
    await dedo.up();
    await tester.pump();
    expect(creados.single.buscado, greaterThan(const Duration(seconds: 90)));

    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('los controles no tapan el vídeo después de una carga',
      (tester) async {
    await reproducir(tester);
    await tester.tap(find.byTooltip('Pantalla completa'));
    await tester.pump();
    final c = creados.single;
    // En Android, isPlaying es falso mientras carga.
    c.value = c.value.copyWith(isBuffering: true, isPlaying: false);
    await tester.pump(const Duration(seconds: 4));
    c.value = c.value.copyWith(isBuffering: false, isPlaying: true);
    await tester.pump();
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('al reanudar, los controles siguen visibles 3 segundos',
      (tester) async {
    await reproducir(tester);
    await tester.tap(find.byTooltip('Pantalla completa'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await creados.single.pause();
    await tester.pump();
    await tester.tap(find.byTooltip('Reproducir'));
    await tester.pump();
    expect(creados.single.value.isPlaying, isTrue);
    expect(find.byType(Slider), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('la rueda sale al cargar, pero no al terminar', (tester) async {
    await reproducir(tester);
    final c = creados.single;
    c.value = c.value.copyWith(isBuffering: true, isPlaying: false);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    c.value = c.value.copyWith(isCompleted: true);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  for (final caso in ['desaparece el reproductor', 'falla el vídeo']) {
    testWidgets('a pantalla completa, si $caso, se cierra sin errores',
        (tester) async {
      late StateSetter cambiar;
      var visible = true;
      await tester.pumpWidget(app(StatefulBuilder(builder: (_, set) {
        cambiar = set;
        return visible ? reproductor() : const Text('ya no es premium');
      })));
      await tester.tap(find.byTooltip('Reproducir'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byTooltip('Pantalla completa'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      if (caso == 'falla el vídeo') {
        creados.single.value = const VideoPlayerValue.erroneous('sin conexión');
      } else {
        cambiar(() => visible = false);
      }
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Salir de pantalla completa'), findsNothing);
      expect(
          find.text(caso == 'falla el vídeo' ? 'Reintentar' : 'ya no es premium'),
          findsOneWidget);
      expect(creados.single.disposed, isTrue);
      expect(orientaciones().last, isEmpty);
    });
  }

  testWidgets('al girar el móvil a pantalla completa sigue el mismo vídeo',
      (tester) async {
    // Reproduce el cambio de la pantalla de móvil a la de tableta (479 px).
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(app(Builder(builder: (context) {
      final hijo = KeyedSubtree(key: key, child: reproductor());
      return MediaQuery.sizeOf(context).width < 479
          ? Padding(padding: EdgeInsets.zero, child: hijo)
          : Column(children: [hijo]);
    })));
    await tester.tap(find.byTooltip('Reproducir'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('1,25×'));
    await creados.single.seekTo(const Duration(seconds: 42));
    await tester.tap(find.byTooltip('Pantalla completa'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    tester.view.physicalSize = const Size(800, 400);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(creados, hasLength(1));
    expect(creados.single.disposed, isFalse);
    expect(creados.single.value.isPlaying, isTrue);
    expect(creados.single.value.position, const Duration(seconds: 42));
    expect(creados.single.value.playbackSpeed, 1.25);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('la pantalla sigue encendida solo mientras se reproduce',
      (tester) async {
    final avisos = <Object?>[];
    const canal = MethodChannel('merakitales/screen');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal,
        (call) async {
      avisos.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null));

    await reproducir(tester);
    expect(avisos, [true]);
    await creados.single.pause();
    expect(avisos, [true, false]);
    await creados.single.play();
    await tester.pumpWidget(app(const SizedBox()));
    expect(avisos, [true, false, true, false]);
  });

  test('TalesRecord lee video_url y admite que falte', () {
    final ref = FakeFirebaseFirestore().collection('tales').doc('x');
    final con = TalesRecord.getDocumentFromData(
        {'video_url': 'https://example.com/v.mp4'}, ref);
    final sin = TalesRecord.getDocumentFromData({}, ref);
    expect(con.videoUrl, 'https://example.com/v.mp4');
    expect(con.hasVideoUrl(), isTrue);
    expect(sin.videoUrl, '');
    expect(sin.hasVideoUrl(), isFalse);
  });
}
