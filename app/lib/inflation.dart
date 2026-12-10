import 'calc.dart';
import 'deadline.dart';
import 'model.dart';

/// AAAA-MM do mês seguinte.
String nextMonth(String ym) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7));
  return m == 12 ? '${y + 1}-01' : '$y-${(m + 1).toString().padLeft(2, '0')}';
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

/// Rendimento × inflação no ano do último IPCA publicado (de janeiro até esse mês).
class InflationYear {
  final int year;
  final String to; // último mês com IPCA (AAAA-MM)
  final double ipca, selic; // em fração
  final double? money; // R$ acima da inflação no fundo do casal (antes do imposto)
  const InflationYear(this.year, this.to, this.ipca, this.selic, this.money);
  double get real => realGain(selic, ipca);
}

/// Compara o Tesouro Reserva (Selic) com o IPCA no ano: de 1º de janeiro até o fim do último mês com IPCA.
/// [upTo] limita ao mês (para a retrospectiva de um ano que já passou).
InflationYear? inflationYear(AppData d, SelicIndex selic, Portfolio? p, {int? year}) {
  var to = lastIpcaMonth(d.ipca);
  if (to == null) return null;
  final y = year ?? int.parse(to.substring(0, 4));
  if ('$y-12'.compareTo(to) < 0) to = '$y-12';
  if (int.parse(to.substring(0, 4)) != y) return null; // ainda sem IPCA deste ano
  final ipca = ipcaBetween(d.ipca, '$y-01', to);
  if (ipca == null) return null;
  final startDate = '${y - 1}-12-31';
  final endDate = lastDayOf(to).compareTo(d.today) > 0 ? d.today : lastDayOf(to);
  final sel = selic.factor(startDate, endDate) - 1;
  double? money;
  if (p != null && p.movements.isNotEmpty) {
    final flows = [
      for (final m in p.movements)
        if (m.type != MoveType.pulo && m.date.compareTo(startDate) > 0 && m.date.compareTo(endDate) <= 0)
          (m.date, m.type == MoveType.aporte ? m.amount : -m.amount),
    ];
    final start = p.snapshot(startDate).gross, end = p.snapshot(endDate).gross;
    if (start > 0 || flows.isNotEmpty) money = aboveInflation(start: start, end: end, flows: flows, ipca: d.ipca, from: '$y-01', to: to);
  }
  return InflationYear(y, to, ipca, sel, money);
}
