// Resumo de um mês: quanto rendeu, quem aportou, metas e marcos.

import 'calc.dart';
import 'milestones.dart';
import 'model.dart';
import 'state.dart';
import 'trip.dart';

class GoalMonth {
  final Goal goal;
  final double before, after; // % do caminho (0..1) no início e no fim do mês
  const GoalMonth(this.goal, this.before, this.after);
}

class MonthSummary {
  final String month; // AAAA-MM
  final Snapshot start, end; // casal, no último dia do mês anterior e no fim do mês
  final double contributed, withdrawn;
  final Map<int, double> byPerson; // aportes no mês
  final List<GoalMonth> goals;
  final List<Milestone> milestones;
  final int streak;
  final List<Purchase> purchases; // compras da viagem feitas no mês
  final List<Installment> installments; // parcelas que vencem no mês
  final double tripSpent; // saiu do fundo para pagar compras da viagem (já incluído em withdrawn)
  const MonthSummary(this.month, this.start, this.end, this.contributed, this.withdrawn, this.byPerson, this.goals, this.milestones, this.streak,
      this.purchases, this.installments, this.tripSpent);

  /// O que entrou do bolso no mês, sem contar o que saiu para pagar a viagem.
  double get fromPocket => contributed - (withdrawn - tripSpent);

  /// Rendimento do mês: o que o patrimônio cresceu além do que entrou do bolso.
  double get earnings => (end.gross - start.gross) - (contributed - withdrawn);
  bool get isEmpty => start.gross <= 0 && contributed <= 0;
}

/// Mês anterior ao de [today] (AAAA-MM).
String previousMonth(String today) => shiftMonth(today.substring(0, 7), -1);

String shiftMonth(String ym, int n) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7)) - 1 + n;
  final yy = y + (m >= 0 ? m ~/ 12 : (m - 11) ~/ 12);
  final mm = ((m % 12) + 12) % 12 + 1;
  return '${yy.toString().padLeft(4, '0')}-${mm.toString().padLeft(2, '0')}';
}

/// Mês do resumo que o atalho da tela do casal mostra (o mês passado), ou null antes do primeiro mês com registros.
String? summaryMonth(AppData d) {
  final ym = previousMonth(d.today), first = firstMonth(d);
  return first == null || first.compareTo(ym) > 0 ? null : ym;
}

/// Primeiro mês com registro (AAAA-MM), ou null.
String? firstMonth(AppData d) => d.movements.isEmpty ? null : (d.movements.map((m) => m.date).reduce((a, b) => a.compareTo(b) < 0 ? a : b)).substring(0, 7);

MonthSummary monthSummary(AppState s, String ym) {
  final d = s.data!, p = s.portfolio!;
  final startDate = monthEnd(shiftMonth(ym, -1), d.today);
  final endDate = monthEnd(ym, d.today);
  var inn = 0.0, out = 0.0, trip = 0.0;
  final byPerson = <int, double>{for (final x in d.people) x.id: 0};
  for (final m in d.movements) {
    if (!m.date.startsWith(ym)) continue;
    if (m.type == MoveType.aporte) {
      inn += m.amount;
      byPerson[m.personId] = (byPerson[m.personId] ?? 0) + m.amount;
    } else if (m.type == MoveType.saque) {
      out += m.amount;
      if (m.origin == 'compra') trip += m.amount;
    }
  }
  final goals = <GoalMonth>[];
  for (final g in d.goals) {
    final target = s.goalTargetBrl(g);
    if (target <= 0) continue;
    if (g.createdOn.length >= 7 && g.createdOn.substring(0, 7).compareTo(ym) > 0) continue; // meta criada depois desse mês
    double at(String date) => (s.goalValueAt(g, date) / target).clamp(0, 1).toDouble();
    goals.add(GoalMonth(g, at(startDate), at(endDate)));
  }
  return MonthSummary(
    ym,
    p.snapshot(startDate),
    p.snapshot(endDate),
    inn,
    out,
    byPerson,
    goals,
    milestonesIn(s, ym),
    p.streak(both: true, people: d.people.map((e) => e.id).toList(), asOf: endDate),
    d.purchases.where((x) => x.date.startsWith(ym)).toList(),
    installmentsIn(d, ym),
    trip,
  );
}
