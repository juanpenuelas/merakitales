import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/components/tale_media.dart';

class _Reproductor extends StatefulWidget {
  const _Reproductor(this.nombre, this.eventos);
  final String nombre;
  final List<String> eventos;
  @override
  State<_Reproductor> createState() => _ReproductorState();
}

class _ReproductorState extends State<_Reproductor> {
  @override
  void initState() {
    super.initState();
    widget.eventos.add('abre ${widget.nombre}');
  }

  @override
  void dispose() {
    widget.eventos.add('cierra ${widget.nombre}');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text('reproductor ${widget.nombre}');
}

void main() {
  late List<String> eventos;
  setUp(() => eventos = []);

  TaleMedia media({bool video = true, bool audio = true, Key? key}) => TaleMedia(
        key: key,
        isSpanish: true,
        video: video ? _Reproductor('vídeo', eventos) : null,
        audio: audio ? _Reproductor('audio', eventos) : null,
      );
  Widget app(Widget child) => MaterialApp(theme: ThemeData(useMaterial3: false), home: Scaffold(body: child));

  testWidgets('empieza en Vídeo y solo existe un reproductor', (tester) async {
    await tester.pumpWidget(app(media()));
    expect(find.text('reproductor vídeo'), findsOneWidget);
    expect(find.text('reproductor audio'), findsNothing);

    await tester.tap(find.text('Audio'));
    await tester.pumpAndSettle();
    expect(find.text('reproductor vídeo'), findsNothing);
    expect(find.text('reproductor audio'), findsOneWidget);
    expect(eventos, containsAll(['abre vídeo', 'abre audio', 'cierra vídeo']));
    expect(eventos, hasLength(3));
  });

  testWidgets('con uno solo no hay selector; sin ninguno no hay nada',
      (tester) async {
    await tester.pumpWidget(app(media(audio: false)));
    expect(find.text('reproductor vídeo'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);

    await tester.pumpWidget(app(media(video: false)));
    expect(find.text('reproductor audio'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);

    await tester.pumpWidget(app(media(video: false, audio: false)));
    expect(find.byType(_Reproductor), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('al cambiar de pantalla conserva el reproductor y la pestaña',
      (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(app(Padding(
        padding: EdgeInsets.zero, child: media(key: key))));
    await tester.tap(find.text('Audio'));
    await tester.pumpAndSettle();
    eventos.clear();

    await tester.pumpWidget(app(Column(children: [media(key: key)])));
    expect(find.text('reproductor audio'), findsOneWidget);
    expect(eventos, isEmpty);
  });
}
