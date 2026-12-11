// "Por que rendeu isso?": a conta do rendimento de um mês com os números do casal, sem jargão.
// O fundo rende a Selic nos dias úteis: o que já estava lá rende o mês todo; cada aporte rende só depois que entra.

import 'dart:math' as math;

import 'calc.dart';
import 'model.dart';

/// Um pedaço da conta: o que já estava no fundo (date == null) ou um aporte/saque do mês.
class EarnedPart {
  final String? date;
  final MoveType? type;
  final double amount;
  final int days; // dias úteis em que esse dinheiro rendeu (ou deixou de render, no saque) dentro do mês
  final double earned; // negativo no saque: o que o dinheiro sacado deixou de render
  const EarnedPart(this.date, this.type, this.amount, this.days, this.earned);
}

class WhyEarned {
  final int businessDays;
  final double dailyRate; // média por dia útil, em fração (0,00055 = 0,055%)
  final List<EarnedPart> parts;
  final double total; // o rendimento do mês, como no resumo
  const WhyEarned(this.businessDays, this.dailyRate, this.parts, this.total);

  /// A mesma taxa em um ano (252 dias úteis).
  double get yearlyRate => math.pow(1 + dailyRate, 252).toDouble() - 1;

  /// Centavos que a soma das partes não explica (arredondamentos).
  double get other => total - parts.fold(0.0, (a, p) => a + p.earned);
}

/// [startDate]: último dia do mês anterior; [endDate]: fim do mês (ou hoje, no mês em andamento).
/// [startValue]: quanto o fundo valia em [startDate]; [total]: o rendimento do mês (o mesmo do resumo).
WhyEarned whyEarned({
  required SelicIndex selic,
  required List<Movement> moves,
  required String startDate,
  required String endDate,
  required double startValue,
  required double total,
}) {
  // o dinheiro rende nos dias úteis depois da data (o dia em que entra não conta), até o fim do período
  int daysAfter(String from) => selic.dates.where((d) => d.compareTo(from) > 0 && d.compareTo(endDate) <= 0).length;
  final n = daysAfter(startDate);
  final f = selic.factor(startDate, endDate);
  final daily = n == 0 ? 0.0 : math.pow(f, 1 / n).toDouble() - 1;
  return WhyEarned(n, daily, [
    if (startValue > 0.005) EarnedPart(null, null, startValue, n, startValue * (f - 1)),
    for (final m in moves)
      if (m.type != MoveType.pulo && m.date.compareTo(startDate) > 0 && m.date.compareTo(endDate) <= 0)
        EarnedPart(m.date, m.type, m.amount, daysAfter(m.date), (m.type == MoveType.saque ? -m.amount : m.amount) * (selic.factor(m.date, endDate) - 1)),
  ], total);
}
