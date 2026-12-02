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
