// Plano de compra de moeda e checklist da viagem: contas simples sobre os registros, feitas no celular.

import 'dart:math' as math;

import 'calc.dart';
import 'couple_dates.dart';
import 'currency.dart';
import 'model.dart';

/// Meses de [from] a [to] (AAAA-MM), inclusive.
List<String> monthsBetween(String from, String to) {
  final out = <String>[];
  var y = int.parse(from.substring(0, 4)), m = int.parse(from.substring(5, 7));
  final ey = int.parse(to.substring(0, 4)), em = int.parse(to.substring(5, 7));
  while (y < ey || (y == ey && m <= em)) {
    out.add('${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}');
    if (out.length > 120) break;
    m++;
    if (m > 12) {
      m = 1;
      y++;
    }
  }
  return out;
}

enum PlanPhase { before, during, after }

/// Como está o plano de câmbio hoje: quanto já comprou, quanto comprar por mês e neste mês.
class CurrencyPlanStatus {
  final CurrencyPlan plan;
  final List<String> months;
  final PlanPhase phase;
  final double bought, boughtBrl; // tudo o que já foi comprado nessa moeda para a viagem
  final double boughtThisMonth;
  final double perMonth; // quanto comprar por mês daqui em diante
  final double thisMonthTodo; // quanto ainda falta comprar neste mês
  final Map<String, double> byMonth; // comprado em cada mês do plano
  final List<String> reminders; // datas (AAAA-MM-DD) dos próximos lembretes
  const CurrencyPlanStatus(this.plan, this.months, this.phase, this.bought, this.boughtBrl, this.boughtThisMonth, this.perMonth,
      this.thisMonthTodo, this.byMonth, this.reminders);

  double get remaining => math.max(0, plan.total - bought);
  double get progress => plan.total <= 0 ? 0 : math.min(1, bought / plan.total);
  double get avgRate => bought <= 0 ? 0 : boughtBrl / bought;
  bool get complete => remaining <= 0;
}

CurrencyPlanStatus planStatus(Goal g, CurrencyPlan plan, List<Purchase> purchases, String today) {
  final cur = today.substring(0, 7);
  final months = monthsBetween(plan.from, plan.to);
  final ps = purchases.where((p) => p.goalId == g.id && p.item == 'moeda' && p.currency == plan.currency).toList();
  var bought = 0.0, brl = 0.0, before = 0.0, thisMonth = 0.0;
  final byMonth = <String, double>{};
  for (final p in ps) {
    bought += p.value;
    brl += p.brl;
    final ym = p.date.substring(0, 7);
    if (ym.compareTo(cur) < 0) before += p.value;
    if (ym == cur) thisMonth += p.value;
    byMonth[ym] = (byMonth[ym] ?? 0) + p.value;
  }
  final phase = cur.compareTo(plan.from) < 0
      ? PlanPhase.before
      : cur.compareTo(plan.to) > 0
          ? PlanPhase.after
          : PlanPhase.during;
  var perMonth = 0.0, todo = 0.0;
  if (phase == PlanPhase.before) {
    perMonth = math.max(0, plan.total - bought) / months.length;
  } else if (phase == PlanPhase.during) {
    final left = months.length - months.indexOf(cur);
    perMonth = math.max(0, plan.total - before) / left;
    todo = math.max(0, perMonth - thisMonth);
    // centavos de diferença não contam como "falta"
    if (todo < perMonth * 0.02) todo = 0;
  }
  final reminders = <String>[];
  if (bought < plan.total && phase != PlanPhase.after) {
    for (final m in months) {
      if (m.compareTo(cur) < 0) continue;
      if (m == cur && todo <= 0) continue;
      final day = '$m-${plan.day.toString().padLeft(2, '0')}';
      if (day.compareTo(today) >= 0) reminders.add(day);
    }
  }
  return CurrencyPlanStatus(plan, months, phase, bought, brl, thisMonth, perMonth, todo, byMonth, reminders);
}

/// Viagem para fora do Brasil (pela bandeira ou pela moeda da meta).
bool isAbroad(Goal g) => (g.country != null && g.country != 'BR') || g.currency != 'BRL';

/// Lista sugerida do que fazer antes da viagem. Com a data da ida, cada item ganha um prazo
/// (o que já teria passado fica sem prazo, para não gerar avisos atrasados).
List<(String, String?)> suggestedChecklist(Goal g, String today) {
  final abroad = isAbroad(g);
  final trip = g.tripDate;
  String? before(int days) {
    if (trip == null) return null;
    final d = isoDate(parseIso(trip).subtract(Duration(days: days)));
    return d.compareTo(today) < 0 ? null : d;
  }

  return [
    if (abroad) ('Passaporte válido (ou RG, conforme o país)', before(60)),
    if (abroad) ('Conferir visto e vacinas exigidas', before(45)),
    ('Contratar seguro viagem', before(15)),
    if (abroad) ('Cartão para usar lá fora (Wise ou internacional)', before(10)),
    ('Reservar o transporte do aeroporto', before(7)),
    if (abroad) ('Chip ou eSIM de internet', before(5)),
    ('Fazer o check-in online', before(1)),
    ('Baixar reservas, mapas e documentos offline', before(1)),
  ];
}

/// Avisos que o Android agenda: cancelamento grátis (3 dias antes), tarefas do checklist (3 dias antes),
/// o dia de comprar moeda do plano e o vencimento dos meus investimentos (7 dias antes; [open] diz se ainda tem
/// dinheiro nele). Só textos, sem valores.
List<Map<String, Object?>> nativeDeadlines(AppData d, {bool Function(Investment i)? open}) {
  bool mine(Goal g) => g.isCouple || g.personId == d.me.id;
  final goals = {for (final g in d.goals) g.id: g};
  return [
    for (final p in d.purchases)
      if (p.cancelUntil != null && p.cancelUntil!.compareTo(d.today) >= 0) {'id': p.id, 'data': p.cancelUntil, 'nome': p.description, 'tipo': 'cancelar'},
    for (final c in d.checklist)
      if (!c.done && c.deadline != null && c.deadline!.compareTo(d.today) >= 0 && goals[c.goalId] != null && mine(goals[c.goalId]!))
        {'id': c.id, 'data': c.deadline, 'nome': c.item, 'tipo': 'tarefa'},
    for (final g in d.goals)
      if (g.currencyPlan != null && mine(g))
        for (final day in planStatus(g, g.currencyPlan!, d.purchases, d.today).reminders.take(12))
          {'id': g.id, 'data': day, 'nome': 'Comprar ${currencyOf(g.currencyPlan!.currency)?.name.toLowerCase() ?? g.currencyPlan!.currency} · ${g.name}', 'tipo': 'cambio'},
    for (final i in d.investments)
      if (i.personId == d.me.id && i.maturity != null && i.maturity!.compareTo(d.today) >= 0 && (open?.call(i) ?? true))
        {'id': i.id, 'data': i.maturity, 'nome': i.name, 'tipo': 'vencimento'},
    // datas do casal: o celular lembra 3 semanas antes (aniversário da outra pessoa e de namoro), sem valores
    for (final (k, c) in coupleDates(d).indexed) {'id': k + 1, 'data': c.date, 'nome': c.label, 'tipo': 'data'},
  ];
}
