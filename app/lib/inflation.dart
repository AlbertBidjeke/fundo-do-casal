import 'calc.dart';
import 'deadline.dart';
import 'model.dart';

/// AAAA-MM do mês seguinte.
String nextMonth(String ym) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7));
  return m == 12 ? '${y + 1}-01' : '$y-${(m + 1).toString().padLeft(2, '0')}';
}

/// AAAA-MM do mês anterior.
String prevMonth(String ym) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7));
  return m == 1 ? '${y - 1}-12' : '$y-${(m - 1).toString().padLeft(2, '0')}';
}

/// Inflação (IPCA) acumulada nos meses de [from] a [to] (AAAA-MM, inclusive), em fração (0,04 = 4%).
/// null se faltar algum mês no meio.
double? ipcaBetween(Map<String, double> ipca, String from, String to) {
  var f = 1.0;
  for (var m = from; m.compareTo(to) <= 0; m = nextMonth(m)) {
    final v = ipca[m];
    if (v == null) return null;
    f *= 1 + v / 100;
  }
  return f - 1;
}

/// Último mês com IPCA publicado (AAAA-MM).
String? lastIpcaMonth(Map<String, double> ipca) => ipca.isEmpty ? null : ipca.keys.reduce((a, b) => a.compareTo(b) > 0 ? a : b);

/// Ganho real: quanto [nominal] rendeu acima de [inflation] (os dois em fração).
double realGain(double nominal, double inflation) => (1 + nominal) / (1 + inflation) - 1;

/// Quanto o dinheiro ficou acima (ou abaixo, negativo) da inflação de [from] a [to]: o valor final menos
/// o valor inicial e cada aporte/saque ([flows]: data e valor, saque negativo) corrigidos pelo IPCA até [to].
/// O mês em que o dinheiro entrou não é corrigido (ele entrou no meio do mês). Antes do imposto.
double aboveInflation({
  required double start,
  required double end,
  required List<(String, double)> flows,
  required Map<String, double> ipca,
  required String from,
  required String to,
}) {
  var corrected = start * (1 + (ipcaBetween(ipca, from, to) ?? 0));
  for (final (date, amount) in flows) {
    corrected += amount * (1 + (ipcaBetween(ipca, nextMonth(date.substring(0, 7)), to) ?? 0));
  }
  return end - corrected;
}

/// Correção de uma meta em reais pelo IPCA, como o reajuste do combinado: o valor foi digitado em preços de [since]
/// (AAAA-MM) e sobe todo janeiro com a inflação do ano que acabou (só dos meses depois de [since]). Conta até o ano
/// passado de [today], e cada ano só depois que sai o IPCA de dezembro. Fator: 1,045 = subiu 4,5%.
double goalInflationFactor({required String since, required String today, required Map<String, double> ipca}) {
  var f = 1.0;
  final lastYear = int.parse(today.substring(0, 4)) - 1;
  final from = nextMonth(since);
  for (var y = int.parse(from.substring(0, 4)); y <= lastYear; y++) {
    final inf = ipcaBetween(ipca, from.compareTo('$y-01') > 0 ? from : '$y-01', '$y-12');
    if (inf == null) break; // ano ainda sem o IPCA de dezembro: a correção dele espera
    f *= 1 + inf;
  }
  return f;
}

/// [cents] corrigido por [factor], arredondado para cima em reais. Inflação negativa não baixa a meta.
int correctedCents(int cents, double factor) => factor <= 1 ? cents : ((cents * factor).round() + 99) ~/ 100 * 100;

/// Janeiro (AAAA-01) em que uma meta com valor em preços de [since] (AAAA-MM) sobe pela primeira vez: o mês do valor
/// não conta, então uma meta de dezembro só sobe no janeiro de um ano e um mês depois.
String firstGoalCorrection(String since) => '${int.parse(nextMonth(since).substring(0, 4)) + 1}-01';

/// Quanto o dinheiro precisaria valer em cada data de [dates] (AAAA-MM-DD) só para acompanhar a inflação: cada
/// aporte até a data (saque, negativo) corrigido pelo IPCA dos meses depois do dele até o mês da data, no máximo até
/// o último IPCA publicado. Como em [aboveInflation], o mês em que o dinheiro entrou não é corrigido. null sem IPCA.
List<double>? inflationLine(List<String> dates, List<Movement> moves, Map<String, double> ipca) {
  final last = lastIpcaMonth(ipca);
  if (last == null) return null;
  final first = ipca.keys.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
  // IPCA acumulado até o fim de cada mês (mês sem número no meio: 0%)
  final index = <String, double>{};
  var acc = 1.0;
  for (var m = first; m.compareTo(last) <= 0; m = nextMonth(m)) {
    acc *= 1 + (ipca[m] ?? 0) / 100;
    index[m] = acc;
  }
  double at(String ym) => ym.compareTo(first) < 0 ? 1.0 : (index[ym] ?? acc);
  final flows = [for (final m in moves) if (m.type != MoveType.pulo) m]..sort((a, b) => a.date.compareTo(b.date));
  return [
    for (final date in dates)
      flows
          .takeWhile((m) => m.date.compareTo(date) <= 0)
          .fold(0.0, (v, m) => v + (m.type == MoveType.aporte ? m.amount : -m.amount) * at(date.substring(0, 7)) / at(m.date.substring(0, 7))),
  ];
}

/// Rendimento × inflação de [from] a [to] (AAAA-MM): no ano (de janeiro até o último IPCA) ou em 12 meses.
class InflationYear {
  final int year; // ano do último mês
  final String from, to; // primeiro e último mês com IPCA (AAAA-MM)
  final double ipca, selic; // em fração
  final double? money; // R$ acima da inflação no fundo do casal (antes do imposto)

  /// Parte do rendimento que iria para o imposto (IR + IOF) sacando tudo no fim do período: a do fundo de vocês
  /// (cada aporte com o seu tempo) ou, sem dinheiro no fundo, a do IR pelo tempo do período.
  final double taxRate;

  /// R$ que o fundo rendeu no período, antes do imposto (null sem dinheiro no fundo).
  final double? earned;
  const InflationYear(this.year, this.from, this.to, this.ipca, this.selic, this.money, [this.taxRate = 0, this.earned]);
  double get real => realGain(selic, ipca);

  /// Ganho real depois do imposto: o rendimento do Tesouro Reserva sem a parte do imposto, contra o IPCA.
  double get realAfterTax => realGain(selic * (1 - taxRate), ipca);

  /// R$ acima da inflação depois do imposto.
  double? get moneyAfterTax => money == null ? null : money! - (earned != null && earned! > 0 ? earned! * taxRate : 0);
  /// Começa em janeiro: o ano até o último IPCA (senão, 12 meses).
  bool get yearToDate => from == '$year-01';
}

/// Compara o Tesouro Reserva (Selic) com o IPCA no ano: de 1º de janeiro até o fim do último mês com IPCA.
/// [year] escolhe um ano que já passou (para a retrospectiva).
InflationYear? inflationYear(AppData d, SelicIndex selic, Portfolio? p, {int? year}) {
  var to = lastIpcaMonth(d.ipca);
  if (to == null) return null;
  final y = year ?? int.parse(to.substring(0, 4));
  if ('$y-12'.compareTo(to) < 0) to = '$y-12';
  if (int.parse(to.substring(0, 4)) != y) return null; // ainda sem IPCA deste ano
  return _inflationPeriod(d, selic, p, '$y-01', to);
}

/// O mesmo nos 12 meses até o último IPCA publicado. null se falta algum desses meses (o app guarda o IPCA desde
/// janeiro de 2026, quando o casal começou: os 12 meses só fecham com o IPCA de dezembro de 2026).
InflationYear? inflation12Months(AppData d, SelicIndex selic, Portfolio? p) {
  final to = lastIpcaMonth(d.ipca);
  if (to == null) return null;
  var from = to;
  for (var k = 0; k < 11; k++) {
    from = prevMonth(from);
  }
  return _inflationPeriod(d, selic, p, from, to);
}

InflationYear? _inflationPeriod(AppData d, SelicIndex selic, Portfolio? p, String from, String to) {
  final ipca = ipcaBetween(d.ipca, from, to);
  if (ipca == null) return null;
  final startDate = lastDayOf(prevMonth(from));
  final endDate = lastDayOf(to).compareTo(d.today) > 0 ? d.today : lastDayOf(to);
  final sel = selic.factor(startDate, endDate) - 1;
  double? money, earned;
  var taxRate = irRate(daysBetween(startDate, endDate)); // sem dinheiro no fundo: como se ficasse aplicado o período todo
  if (p != null && p.movements.isNotEmpty) {
    final flows = [
      for (final m in p.movements)
        if (m.type != MoveType.pulo && m.date.compareTo(startDate) > 0 && m.date.compareTo(endDate) <= 0)
          (m.date, m.type == MoveType.aporte ? m.amount : -m.amount),
    ];
    final first = p.snapshot(startDate), last = p.snapshot(endDate);
    final start = first.gross, end = last.gross;
    if (start > 0 || flows.isNotEmpty) {
      money = aboveInflation(start: start, end: end, flows: flows, ipca: d.ipca, from: from, to: to);
      earned = end - start - flows.fold(0.0, (a, f) => a + f.$2);
      // a parte do rendimento que o imposto levaria se sacassem tudo no fim do período
      if (last.unrealized > 0) taxRate = last.tax / last.unrealized;
    }
  }
  return InflationYear(int.parse(to.substring(0, 4)), from, to, ipca, sel, money, taxRate, earned);
}
