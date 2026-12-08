import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/pages/paywall_widget.dart';
import 'package:merakitales/services/subscription_service.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

class MockPremiumProvider extends ChangeNotifier implements PremiumProvider {
  MockPremiumProvider(this._offerings);
  final Offerings _offerings;
  Package? purchased;
  SubscriptionOption? purchasedOption;
  bool sheetShown = false;
  String? typedCode;
  SubscriptionOption? codeOption;
  Map<Package, int> trialDays = {};

  @override
  bool isPremium = false;
  @override
  bool get isLoadingOfferings => false;
  @override
  Offerings? get offerings => _offerings;
  @override
  CustomerInfo? get customerInfo => null;
  @override
  Future<void> init() async {}
  @override
  Future<void> loadOfferings() async {}
  @override
  Future<bool> purchasePackage(Package package) async {
    purchased = package;
    return false;
  }

  @override
  Future<bool> restorePurchases() async => false;
  @override
  int? trialDaysFor(Package package) => trialDays[package];
  @override
  Future<void> presentCodeRedemptionSheet() async => sheetShown = true;
  @override
  Future<SubscriptionOption?> optionForInviteCode(String typed) async {
    typedCode = typed;
    return codeOption;
  }

  @override
  Future<bool> purchaseOption(SubscriptionOption option) async {
    purchasedOption = option;
    return false;
  }

  @override
  Future<void> updatePremiumStatus(bool isPremiumStatus) async {}
}

const _ctx = PresentedOfferingContext('default', null, null);

Package _pkg(String id, PackageType type, double price, String priceString,
        {String? perMonth}) =>
    Package(
      id,
      type,
      StoreProduct(id, '', id, price, priceString, 'EUR',
          pricePerMonthString: perMonth),
      _ctx,
    );

final _monthly = _pkg(r'$rc_monthly', PackageType.monthly, 3.99, '3,99 €');
final _annual = _pkg(r'$rc_annual', PackageType.annual, 29.99, '29,99 €',
    perMonth: '2,50 €');

Offerings _offerings({Package? monthly, Package? annual}) => Offerings({},
    current: Offering(
      'default',
      '',
      const {},
      [if (monthly != null) monthly, if (annual != null) annual],
      monthly: monthly,
      annual: annual,
    ));

Future<MockPremiumProvider> _pump(WidgetTester tester,
        {Package? monthly, Package? annual}) =>
    _pumpWith(tester,
        MockPremiumProvider(_offerings(monthly: monthly, annual: annual)));

Future<MockPremiumProvider> _pumpWith(
    WidgetTester tester, MockPremiumProvider provider) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<PremiumProvider>.value(
    value: provider,
    child: const MaterialApp(
      locale: Locale('es'),
      supportedLocales: [Locale('en'), Locale('es')],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: PaywallWidget(),
    ),
  ));
  await tester.pump();
  return provider;
}

Future<void> _buy(WidgetTester tester) => _gate(tester, 'Hazte Premium');

Future<void> _gate(WidgetTester tester, String boton) async {
  await tester.tap(find.text(boton));
  await tester.pumpAndSettle();
  final q = tester.widget<Text>(find.byWidgetPredicate(
      (w) => w is Text && RegExp(r'\d+\s*x\s*\d+').hasMatch(w.data ?? '')));
  final m = RegExp(r'(\d+)\s*x\s*(\d+)').firstMatch(q.data!)!;
  await tester.enterText(find.byType(TextField),
      '${int.parse(m.group(1)!) * int.parse(m.group(2)!)}');
  await tester.tap(find.text('Enviar'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('anual marcado por defecto', (tester) async {
    await _pump(tester, monthly: _monthly, annual: _annual);
    expect(find.text('29,99 € al año', findRichText: true), findsOneWidget);
    expect(find.text('Sale a 2,50 € al mes'), findsOneWidget);
    expect(find.text('AHORRA 37 %'), findsOneWidget);
    expect(find.textContaining('se renueva cada año'), findsOneWidget);
  });

  testWidgets('el plan elegido se anuncia como seleccionado', (tester) async {
    final h = tester.ensureSemantics();
    await _pump(tester, monthly: _monthly, annual: _annual);
    bool elegido(String t) => tester
        .getSemantics(find.text(t, findRichText: true))
        .hasFlag(SemanticsFlag.isSelected);
    expect(elegido('29,99 € al año'), isTrue);
    expect(elegido('3,99 € al mes'), isFalse);
    h.dispose();
  });

  testWidgets('al elegir mensual cambia el texto legal', (tester) async {
    await _pump(tester, monthly: _monthly, annual: _annual);
    await tester.tap(find.text('Mensual'));
    await tester.pump();
    expect(find.textContaining('se renueva cada mes'), findsOneWidget);
    expect(find.textContaining('se renueva cada año'), findsNothing);
  });

  testWidgets('comprar usa el plan marcado', (tester) async {
    var p = await _pump(tester, monthly: _monthly, annual: _annual);
    await _buy(tester);
    expect(p.purchased, _annual);

    p = await _pump(tester, monthly: _monthly, annual: _annual);
    await tester.tap(find.text('Mensual'));
    await tester.pump();
    await _buy(tester);
    expect(p.purchased, _monthly);
  });

  testWidgets('sin plan anual, solo el mensual', (tester) async {
    await _pump(tester, monthly: _monthly);
    expect(find.text('Mensual'), findsOneWidget);
    expect(find.text('Anual'), findsNothing);
  });

  testWidgets('solo plan anual, sin etiqueta', (tester) async {
    await _pump(tester, annual: _annual);
    expect(find.text('Anual'), findsOneWidget);
    expect(find.textContaining('AHORRA'), findsNothing);
  });

  testWidgets('prueba gratis: se anuncia y el texto legal la explica',
      (tester) async {
    final p =
        MockPremiumProvider(_offerings(monthly: _monthly, annual: _annual));
    p.trialDays[_annual] = 7;
    await _pumpWith(tester, p);
    expect(find.text('Empezar 7 días gratis'), findsOneWidget);
    expect(
        find.text(
            'Gratis 7 días. Después, 29,99 € al año. Cancela cuando quieras.'),
        findsOneWidget);
    expect(find.textContaining('prueba gratuita de 7 días'), findsOneWidget);
    await tester.tap(find.text('Mensual'));
    await tester.pump();
    expect(find.textContaining('días gratis'), findsNothing);
  });

  testWidgets('cabe en un móvil pequeño sin desbordarse', (tester) async {
    final p =
        MockPremiumProvider(_offerings(monthly: _monthly, annual: _annual));
    p.trialDays[_annual] = 7;
    await _pumpWith(tester, p);
    tester.view.physicalSize = const Size(320, 568);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Empezar 7 días gratis'), findsOneWidget);
  });

  group('¿Tienes un código?', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    testWidgets(
        'en iPhone abre la ventana de Apple tras la pregunta para adultos',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final p = await _pump(tester, monthly: _monthly, annual: _annual);
      await _gate(tester, '¿Tienes un código?');
      expect(p.sheetShown, isTrue);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('en Android un código válido compra su oferta', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final p = await _pump(tester, monthly: _monthly, annual: _annual);
      p.codeOption = const SubscriptionOption(
          'mensual-base:codigo-un-mes-gratis',
          'x',
          'x',
          [],
          [],
          false,
          null,
          false,
          null,
          null,
          null,
          null,
          null);
      await _gate(tester, '¿Tienes un código?');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'abuela');
      await tester.tap(find.text('Usar código'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(p.typedCode, 'abuela');
      expect(p.purchasedOption, p.codeOption);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('en Android un código que no existe avisa', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final p = await _pump(tester, monthly: _monthly, annual: _annual);
      await _gate(tester, '¿Tienes un código?');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'NOEXISTE');
      await tester.tap(find.text('Usar código'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(p.purchasedOption, isNull);
      expect(find.text('Este código no es válido.'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
