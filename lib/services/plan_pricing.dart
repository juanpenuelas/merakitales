import 'package:purchases_flutter/purchases_flutter.dart';

/// Porcentaje que se ahorra pagando el plan anual frente a doce meses sueltos.
/// Devuelve null si algún precio no es válido o el ahorro es menor del 5 %
/// (no merece etiqueta).
int? annualSavingsPercent({
  required double monthlyPrice,
  required double annualPrice,
}) {
  if (monthlyPrice <= 0 || annualPrice <= 0) return null;
  final percent = ((1 - annualPrice / (12 * monthlyPrice)) * 100).floor();
  return percent < 5 ? null : percent;
}

int? _periodDays(PeriodUnit unit, int value) => switch (unit) {
      PeriodUnit.day => value,
      PeriodUnit.week => 7 * value,
      PeriodUnit.month => 30 * value,
      PeriodUnit.year => 365 * value,
      PeriodUnit.unknown => null,
    };

/// Días de prueba gratis que la tienda ofrece a este usuario, o null.
/// Android solo devuelve las ofertas para las que el usuario es apto; Apple
/// manda la oferta a todos, así que en iPhone hace falta [iosEligible].
int? freeTrialDays(StoreProduct product, {required bool iosEligible}) {
  if (product.subscriptionOptions != null || product.defaultOption != null) {
    final period = product.defaultOption?.freePhase?.billingPeriod;
    return period == null ? null : _periodDays(period.unit, period.value);
  }
  final intro = product.introductoryPrice;
  if (!iosEligible || intro == null || intro.price != 0) return null;
  return _periodDays(intro.periodUnit, intro.periodNumberOfUnits);
}

/// Oferta oculta de Google que activa el código de invitación escrito, o null
/// si el código no coincide o la tienda no devuelve esa oferta.
SubscriptionOption? optionForCode(
  StoreProduct product,
  String typed, {
  required String? code,
  required String? offerId,
}) {
  if (code == null || offerId == null) return null;
  if (typed.trim().toUpperCase() != code.trim().toUpperCase()) return null;
  for (final o in product.subscriptionOptions ?? const <SubscriptionOption>[]) {
    if (o.id.endsWith(':$offerId')) return o;
  }
  return null;
}
