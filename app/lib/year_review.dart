// Retrospectiva do ano: tudo calculado no celular a partir dos registros (sem IA).

import 'dart:math' as math;

import 'calc.dart';
import 'inflation.dart';
import 'milestones.dart';
import 'model.dart';
import 'state.dart';
import 'trip.dart';

class GoalYear {
  final Goal goal;
  final double start, end; // % do caminho (0..1) no começo e no fim do ano
  const GoalYear(this.goal, this.start, this.end);
}

class GoalForecast {
  final Goal goal;
  final int? months; // meses até chegar, no ritmo do ano (null = não chega em 50 anos)
  const GoalForecast(this.goal, this.months);
}

class YearReview {
  final int year;
  final String startDate, endDate; // 31/12 do ano anterior; 31/12 do ano (ou hoje)
  final bool partial;
  final Snapshot start, end; // fundo do casal
  final double contributed, withdrawn, tripSpent;
  final Map<int, double> byPerson;
  final int monthsElapsed, monthsWithAporte, monthsBoth, bestStreak;
  final Movement? biggest;
  final String? bestMonth;
  final double bestMonthValue;
  final List<GoalYear> goals;
  final List<Purchase> purchases;
  final List<CashBought> cash;
  final List<Milestone> milestones;
  final double selicYear; // quanto a Selic rendeu no período (0,12 = 12%)
  /// Selic × IPCA de janeiro até o último mês com IPCA publicado (null: ainda sem IPCA do ano).
  final InflationYear? inflation;
  final Snapshot otherStart, otherEnd; // outros investimentos
  final double otherFlow; // aplicado − resgatado nos outros investimentos
  final List<GoalForecast> forecasts;
  const YearReview({
    required this.year,
    required this.startDate,
    required this.endDate,
    required this.partial,
    required this.start,
    required this.end,
    required this.contributed,
    required this.withdrawn,
    required this.tripSpent,
    required this.byPerson,
    required this.monthsElapsed,
    required this.monthsWithAporte,
    required this.monthsBoth,
    required this.bestStreak,
    required this.biggest,
    required this.bestMonth,
    required this.bestMonthValue,
    required this.goals,
    required this.purchases,
    required this.cash,
    required this.milestones,
    required this.selicYear,
    this.inflation,
    required this.otherStart,
    required this.otherEnd,
    required this.otherFlow,
    required this.forecasts,
  });

  /// O que o fundo rendeu no ano: o quanto cresceu além do que entrou e saiu.
  double get earnings => (end.gross - start.gross) - (contributed - withdrawn);
  double get otherEarnings => (otherEnd.gross - otherStart.gross) - otherFlow;
  double get avgMonthly => monthsElapsed <= 0 ? 0 : contributed / monthsElapsed;
  double get purchasesBrl => purchases.fold(0.0, (a, p) => a + p.brl);
  /// O fundo do casal teve movimento ou saldo neste ano (anos antes dele podem ter só outros investimentos).
  bool get hasFund => contributed > 0 || withdrawn > 0 || start.gross > 0 || end.gross > 0;
  bool get hasOther => otherStart.gross > 0 || otherEnd.gross > 0 || otherFlow != 0;
  bool get isEmpty => contributed <= 0 && start.gross <= 0 && end.gross <= 0 && !hasOther && purchases.isEmpty;
}

/// Ano da retrospectiva que o atalho da tela do casal mostra (de 15 de dezembro ao fim de janeiro), ou null.
int? reviewTileYear(AppData d) {
  if (d.today.substring(5, 7) != '01' && d.today.substring(5, 10).compareTo('12-15') < 0) return null;
  final year = revealedReviewYear(d.today);
  return reviewYears(d).contains(year) ? year : null;
}

/// A retrospectiva de cada ano fica escondida até 15 de dezembro. Devolve o último ano já liberado.
int revealedReviewYear(String today) {
  final y = int.parse(today.substring(0, 4));
  return today.substring(5, 10).compareTo('12-15') >= 0 ? y : y - 1;
}

/// O casal começou a usar o app em 2026: não há retrospectiva de anos anteriores.
const reviewFirstYear = 2026;

/// Anos com retrospectiva liberada e algum registro, de 2026 (ou do primeiro registro) até o último liberado.
List<int> reviewYears(AppData d) {
  final dates = [...d.movements.map((m) => m.date), ...d.invMoves.map((m) => m.date), ...d.purchases.map((p) => p.date)];
  if (dates.isEmpty) return const [];
  final first = math.max(reviewFirstYear, int.parse(dates.reduce((a, b) => a.compareTo(b) < 0 ? a : b).substring(0, 4)));
  final last = revealedReviewYear(d.today);
  return [for (var y = first; y <= last; y++) y];
}

String _addMonthsYm(String ym, int n) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7)) - 1 + n;
  return '${(y + m ~/ 12).toString().padLeft(4, '0')}-${(m % 12 + 1).toString().padLeft(2, '0')}';
}

/// Mês (AAAA-MM) daqui a [n] meses.
String monthsFromToday(String today, int n) => _addMonthsYm(today.substring(0, 7), n);

YearReview yearReview(AppState s, int year) {
  final d = s.data!, p = s.portfolio!, inv = s.investments!;
  final ys = '$year';
  final startDate = '${year - 1}-12-31';
  final yearEnd = '$year-12-31';
  final partial = d.today.compareTo(yearEnd) < 0;
  final endDate = partial ? d.today : yearEnd;

  var inn = 0.0, out = 0.0, trip = 0.0;
  final byPerson = <int, double>{for (final x in d.people) x.id: 0};
  final byMonth = <String, double>{};
  Movement? biggest;
  for (final m in d.movements) {
    if (!m.date.startsWith(ys)) continue;
    if (m.type == MoveType.aporte) {
      inn += m.amount;
      byPerson[m.personId] = (byPerson[m.personId] ?? 0) + m.amount;
      final ym = m.date.substring(0, 7);
      byMonth[ym] = (byMonth[ym] ?? 0) + m.amount;
      if (biggest == null || m.amount > biggest.amount) biggest = m;
    } else if (m.type == MoveType.saque) {
      out += m.amount;
      if (m.origin == 'compra') trip += m.amount;
    }
  }
  String? bestMonth;
  var bestValue = 0.0;
  for (final e in byMonth.entries) {
    if (e.value > bestValue) {
      bestValue = e.value;
      bestMonth = e.key;
    }
  }

  // meses considerados: de janeiro (ou do mês do primeiro registro, se foi neste ano) até dezembro (ou este mês)
  final first = p.movements.firstOrNull?.date;
  final firstMonth = first != null && first.startsWith(ys) ? int.parse(first.substring(5, 7)) : 1;
  var lastMonth = partial ? (d.today.startsWith(ys) ? int.parse(d.today.substring(5, 7)) : 0) : 12;
  if (first == null || first.compareTo(yearEnd) > 0) lastMonth = 0; // o fundo ainda não existia neste ano
  final monthsElapsed = math.max(0, lastMonth - firstMonth + 1);
  final people = d.people.map((e) => e.id).toList();
  final aportes = <String>{for (final m in d.movements) if (m.type == MoveType.aporte && m.date.startsWith(ys)) '${m.personId}:${m.date.substring(0, 7)}'};
  var withAporte = 0, both = 0, run = 0, best = 0;
  for (var mo = firstMonth; mo <= lastMonth; mo++) {
    final ym = '$ys-${mo.toString().padLeft(2, '0')}';
    final any = people.any((pid) => aportes.contains('$pid:$ym'));
    final all = people.isNotEmpty && people.every((pid) => aportes.contains('$pid:$ym'));
    if (any) withAporte++;
    if (all) both++;
    final ok = people.length > 1 ? all : any;
    run = ok ? run + 1 : 0;
    best = math.max(best, run);
  }

  // metas: % do caminho no começo do ano (ou quando a meta foi criada) e no fim
  final goals = <GoalYear>[];
  for (final g in d.goals) {
    final target = s.goalTargetBrl(g);
    if (target <= 0 || (g.createdOn.isNotEmpty && g.createdOn.compareTo(endDate) > 0)) continue;
    final from = g.createdOn.isNotEmpty && g.createdOn.compareTo(startDate) > 0 ? g.createdOn : startDate;
    double at(String date) => (s.goalValueAt(g, date) / target).clamp(0, 1).toDouble();
    goals.add(GoalYear(g, at(from), at(endDate)));
  }

  final purchases = d.purchases.where((x) => x.date.startsWith(ys)).toList();
  final cashBy = <String, CashBought>{};
  for (final x in purchases.where((x) => x.item == 'moeda')) {
    final c = cashBy[x.currency];
    cashBy[x.currency] = CashBought(x.currency, (c?.amount ?? 0) + x.value, (c?.brl ?? 0) + x.brl);
  }

  // próximo passo: só na retrospectiva do ano atual (ou na do ano que acabou, em janeiro)
  final forecasts = <GoalForecast>[];
  final thisYear = int.parse(d.today.substring(0, 4));
  if ((year == thisYear || (year == thisYear - 1 && d.today.substring(5, 7) == '01')) && monthsElapsed > 0) {
    // no ritmo do ano, cada meta com a sua parte do fundo (a divisão escolhida decide quem enche primeiro)
    final when = s.forecastGoals({for (final p in d.people) p.id: (byPerson[p.id] ?? 0) / monthsElapsed});
    for (final g in d.goals) {
      final target = s.goalTargetBrl(g);
      if (target <= 0 || s.goalCurrent(g) >= target) continue;
      forecasts.add(GoalForecast(g, when[g.id]));
    }
  }

  return YearReview(
    year: year,
    startDate: startDate,
    endDate: endDate,
    partial: partial,
    start: p.snapshot(startDate),
    end: p.snapshot(endDate),
    contributed: inn,
    withdrawn: out,
    tripSpent: trip,
    byPerson: byPerson,
    monthsElapsed: monthsElapsed,
    monthsWithAporte: withAporte,
    monthsBoth: both,
    bestStreak: best,
    biggest: biggest,
    bestMonth: bestMonth,
    bestMonthValue: bestValue,
    goals: goals,
    purchases: purchases,
    cash: cashBy.values.toList(),
    milestones: milestones(s).done.where((m) => m.date.startsWith(ys)).toList(),
    selicYear: (s.selic?.factor(startDate, endDate) ?? 1) - 1,
    inflation: s.selic == null ? null : inflationYear(d, s.selic!, p, year: year),
    otherStart: inv.totalAt(startDate),
    otherEnd: inv.totalAt(endDate),
    otherFlow: inv.netFlow(startDate, endDate),
    forecasts: forecasts,
  );
}
