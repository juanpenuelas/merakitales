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

Offerings _offerings({Package? monthly, Package? annual}) => Offerings({}, current: Offering(
      'default',
      '',
      const {},
      [if (monthly != null) monthly, if (annual != null) annual],
      monthly: monthly,
      annual: annual,
    ));

Future<MockPremiumProvider> _pump(WidgetTester tester,
    {Package? monthly, Package? annual}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final provider =
      MockPremiumProvider(_offerings(monthly: monthly, annual: annual));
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

Future<void> _buy(WidgetTester tester) async {
  await tester.tap(find.text('Obtener Premium'));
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
    expect(find.text('29,99 € / año'), findsOneWidget);
    expect(find.text('Solo 2,50 € al mes'), findsOneWidget);
    expect(find.text('AHORRA 37 %'), findsOneWidget);
    expect(find.textContaining('se renueva cada año'), findsOneWidget);
  });

  testWidgets('el plan elegido se anuncia como seleccionado', (tester) async {
    final h = tester.ensureSemantics();
    await _pump(tester, monthly: _monthly, annual: _annual);
    bool elegido(String t) => tester
        .getSemantics(find.text(t))
        .hasFlag(SemanticsFlag.isSelected);
    expect(elegido('29,99 € / año'), isTrue);
    expect(elegido('3,99 € / mes'), isFalse);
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

  testWidgets('sin plan anual, como hoy', (tester) async {
    await _pump(tester, monthly: _monthly);
    expect(find.text('Suscripción Mensual'), findsOneWidget);
    expect(find.text('Anual'), findsNothing);
  });

  testWidgets('solo plan anual, sin etiqueta', (tester) async {
    await _pump(tester, annual: _annual);
    expect(find.text('Anual'), findsOneWidget);
    expect(find.textContaining('AHORRA'), findsNothing);
  });
}
