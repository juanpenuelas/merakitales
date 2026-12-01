import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/components/speed_selector.dart';

Widget _app({
  double value = 1.0,
  ValueChanged<double>? onChanged,
  bool isSpanish = true,
}) =>
    MaterialApp(
      theme: ThemeData(useMaterial3: false), // como la app
      home: Scaffold(
        body: SpeedSelector(
          value: value,
          onChanged: onChanged ?? (_) {},
          isSpanish: isSpanish,
        ),
      ),
    );

void main() {
  test('ofrece exactamente las cinco velocidades', () {
    expect(playbackSpeeds, [1.0, 1.25, 1.5, 1.75, 2.0]);
  });

  testWidgets('usa coma en español y punto en inglés', (tester) async {
    await tester.pumpWidget(_app());
    for (final t in ['1×', '1,25×', '1,5×', '1,75×', '2×']) {
      expect(find.text(t), findsOneWidget);
    }

    await tester.pumpWidget(_app(isSpanish: false));
    for (final t in ['1×', '1.25×', '1.5×', '1.75×', '2×']) {
      expect(find.text(t), findsOneWidget);
    }
  });

  testWidgets('marca la velocidad actual y devuelve la pulsada',
      (tester) async {
    double? elegida;
    await tester.pumpWidget(_app(value: 1.5, onChanged: (v) => elegida = v));

    final marcadas = tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .where((c) => c.selected);
    expect(marcadas, hasLength(1));
    expect((marcadas.single.label as Text).data, '1,5×');

    await tester.tap(find.text('1,75×'));
    expect(elegida, 1.75);
  });

  testWidgets('cabe a 320 px con texto al 200 % y es accesible',
      (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_app());

    expect(tester.takeException(), isNull);
    for (final chip in find.byType(ChoiceChip).evaluate()) {
      final rect = tester.getRect(find.byWidget(chip.widget));
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, greaterThanOrEqualTo(48));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    expect(find.bySemanticsLabel('Velocidad 1,25×'), findsOneWidget);
    semantics.dispose();
  });
}
