import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/services/plan_pricing.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

const _semana = Period(PeriodUnit.week, 1, 'P1W');
const _mes = Period(PeriodUnit.month, 1, 'P1M');

PricingPhase _gratis(Period p) =>
    PricingPhase(p, null, 1, const Price('Gratis', 0, 'EUR'), null);

SubscriptionOption _opcion(String id, {PricingPhase? free}) => SubscriptionOption(
    id, 'meraki_premium_mensual:mensual-base', 'meraki_premium_mensual',
    const [], const [], !id.contains(':'),
    _mes, false, null, free, null, null, null);

StoreProduct _android({SubscriptionOption? def, List<SubscriptionOption>? opciones}) =>
    StoreProduct('meraki_premium_mensual:mensual-base', '', '', 3.99, '3,99 €', 'EUR',
        defaultOption: def, subscriptionOptions: opciones);

StoreProduct _ios({IntroductoryPrice? intro}) =>
    StoreProduct('meraki_premium_mensual', '', '', 3.99, '3,99 €', 'EUR',
        introductoryPrice: intro);

const _introSemana = IntroductoryPrice(0, '0,00 €', 'P1W', 1, PeriodUnit.week, 1);

void main() {
  test('ahorro anual del 37 %', () {
    expect(annualSavingsPercent(monthlyPrice: 3.99, annualPrice: 29.99), 37);
  });

  test('ahorro menor del 5 % no se anuncia', () {
    expect(annualSavingsPercent(monthlyPrice: 3.99, annualPrice: 46.99), isNull);
  });

  test('precios no positivos devuelven null', () {
    expect(annualSavingsPercent(monthlyPrice: 0, annualPrice: 29.99), isNull);
    expect(annualSavingsPercent(monthlyPrice: 3.99, annualPrice: 0), isNull);
  });

  group('días de prueba gratis', () {
    test('Android: la oferta por defecto con fase gratis de 1 semana da 7', () {
      final p = _android(def: _opcion('mensual-base:prueba-7-dias-mensual', free: _gratis(_semana)));
      expect(freeTrialDays(p, iosEligible: false), 7);
    });

    test('Android: sin fase gratis no hay prueba', () {
      final p = _android(def: _opcion('mensual-base'));
      expect(freeTrialDays(p, iosEligible: false), isNull);
    });

    test('iPhone: oferta gratis de 1 semana y el usuario es apto da 7', () {
      expect(freeTrialDays(_ios(intro: _introSemana), iosEligible: true), 7);
    });

    test('iPhone: si el usuario ya la usó no se anuncia', () {
      expect(freeTrialDays(_ios(intro: _introSemana), iosEligible: false), isNull);
    });

    test('iPhone: una oferta de pago no es prueba gratis', () {
      const pago = IntroductoryPrice(0.99, '0,99 €', 'P1M', 1, PeriodUnit.month, 1);
      expect(freeTrialDays(_ios(intro: pago), iosEligible: true), isNull);
    });
  });

  group('código de invitación en Android', () {
    final oferta = _opcion('mensual-base:codigo-un-mes-gratis', free: _gratis(_mes));
    final p = _android(
        def: _opcion('mensual-base'),
        opciones: [_opcion('mensual-base'), oferta]);

    test('el código correcto, sin importar mayúsculas ni espacios, da su oferta', () {
      expect(optionForCode(p, ' abuela ', code: 'ABUELA', offerId: 'codigo-un-mes-gratis'), oferta);
    });

    test('un código distinto no vale', () {
      expect(optionForCode(p, 'ABUELO', code: 'ABUELA', offerId: 'codigo-un-mes-gratis'), isNull);
    });

    test('sin código configurado no vale nada', () {
      expect(optionForCode(p, '', code: null, offerId: 'codigo-un-mes-gratis'), isNull);
    });

    test('si la tienda no devuelve la oferta, no vale', () {
      expect(optionForCode(p, 'ABUELA', code: 'ABUELA', offerId: 'otra'), isNull);
    });
  });
}
