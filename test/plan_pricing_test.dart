import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/services/plan_pricing.dart';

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
}
