// Conquistas da aba Desafios: os recordes do casal, as medalhas e as contas do desafio das 52 semanas.
// Tudo calculado no celular a partir dos registros.

import 'calc.dart';
import 'model.dart';

/* ------------------------------------------------------------------ desafio das 52 semanas */

/// Valores das 52 semanas: na semana k guardam k vezes [baseCents].
List<int> weekCells(int baseCents) => [for (var k = 1; k <= 52; k++) k * baseCents];

/// Desafio das 52 semanas em andamento (o mais novo), ou null.
SavingsCard? weeksCard(AppData d) => d.cards.where((c) => c.weekly).lastOrNull;

/// Em que semana do desafio estão hoje (1 a 52), contando do dia em que ele começou.
int currentWeek(SavingsCard c, String today) {
  if (c.createdAt.length < 10) return 1;
  final days = parseIso(today).difference(parseIso(c.createdAt.substring(0, 10))).inDays;
  return (days ~/ 7 + 1).clamp(1, 52);
}

/// Dias até começar a próxima semana do desafio (1 a 7).
int daysToNextWeek(SavingsCard c, String today) {
  if (c.createdAt.length < 10) return 7;
  return 7 - parseIso(today).difference(parseIso(c.createdAt.substring(0, 10))).inDays % 7;
}

/// Semanas que já passaram (até a atual) e ainda não foram guardadas.
int weeksBehind(SavingsCard c, String today) {
  final now = currentWeek(c, today);
  return [for (var k = 0; k < now; k++) k].where((k) => !c.marks.containsKey(k)).length;
}

/* ------------------------------------------------------------------ recordes */

class Records {
  /// Mais meses seguidos com os dois aportando.
  final int bestStreak;
  /// Mês (AAAA-MM) em que o casal mais aportou, e quanto.
  final String? bestMonth;
  final int bestMonthCents;
  /// Maior aporte de uma vez.
  final Movement? biggest;
  /// Desafio que mais economizou.
  final Challenge? bestChallenge;
  const Records(this.bestStreak, this.bestMonth, this.bestMonthCents, this.biggest, this.bestChallenge);

  bool get isEmpty => bestStreak == 0 && bestMonth == null && biggest == null && bestChallenge == null;
}

/// Meses seguidos mais longos em que todos de [people] aportaram.
int longestStreak(List<Movement> moves, List<int> people) {
  if (people.isEmpty) return 0;
  final byMonth = <String, Set<int>>{};
  for (final m in moves) {
    if (m.type == MoveType.aporte) byMonth.putIfAbsent(m.date.substring(0, 7), () => {}).add(m.personId);
  }
  final months = byMonth.entries.where((e) => people.every(e.value.contains)).map((e) => e.key).toList()..sort();
  var best = 0, run = 0;
  String? prev;
  for (final ym in months) {
    run = prev != null && _nextMonth(prev) == ym ? run + 1 : 1;
    if (run > best) best = run;
    prev = ym;
  }
  return best;
}

String _nextMonth(String ym) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7));
  return m == 12 ? '${y + 1}-01' : '$y-${(m + 1).toString().padLeft(2, '0')}';
}

Records records(AppData d) {
  final aportes = d.movements.where((m) => m.type == MoveType.aporte).toList();
  final byMonth = <String, int>{};
  Movement? biggest;
  for (final m in aportes) {
    byMonth.update(m.date.substring(0, 7), (v) => v + m.cents, ifAbsent: () => m.cents);
    if (biggest == null || m.cents > biggest.cents) biggest = m;
  }
  String? bestMonth;
  for (final e in byMonth.entries) {
    if (bestMonth == null || e.value > byMonth[bestMonth]!) bestMonth = e.key;
  }
  Challenge? bestChallenge;
  for (final c in d.challenges) {
    if (c.done && (c.savedCents ?? 0) > 0 && (bestChallenge == null || c.savedCents! > bestChallenge.savedCents!)) bestChallenge = c;
  }
  final people = d.people.map((p) => p.id).toList();
  return Records(longestStreak(d.movements, people), bestMonth, bestMonth == null ? 0 : byMonth[bestMonth]!, biggest, bestChallenge);
}

/* ------------------------------------------------------------------ medalhas */

class Medal {
  final String id, emoji, title;
  /// O que fizeram (ganha) ou o que falta fazer (ainda não).
  final String hint;
  final bool won;
  const Medal(this.id, this.emoji, this.title, this.hint, this.won);
}

/// As medalhas, das mais fáceis às mais difíceis. Nenhuma mostra valores: dá para ver no modo discreto.
List<Medal> medals(AppData d) {
  final done = d.challenges.where((c) => c.done).length;
  final aportes = d.movements.where((m) => m.type == MoveType.aporte).toList();
  final weeks = weeksCard(d);
  final weeksDone = weeks == null ? 0 : weeks.marks.keys.where((k) => k < weeks.cells.length).length;
  final cartela = d.cards.any((c) => !c.weekly && c.complete);
  // os dois aportaram no mesmo dia
  final people = d.people.map((p) => p.id).toSet();
  final byDay = <String, Set<int>>{};
  for (final m in aportes) {
    byDay.putIfAbsent(m.date, () => {}).add(m.personId);
  }
  final sameDay = people.length > 1 && byDay.values.any((s) => s.containsAll(people));
  // um desafio que deu certo depois de um que não deu
  final sorted = [...d.challenges]..sort((a, b) => a.month == b.month ? a.id.compareTo(b.id) : a.month.compareTo(b.month));
  final failedAt = sorted.indexWhere((c) => c.status == 'nao_deu');
  final comeback = failedAt >= 0 && sorted.skip(failedAt + 1).any((c) => c.done);
  String? first;
  for (final m in aportes) {
    if (first == null || m.date.compareTo(first) < 0) first = m.date;
  }
  final year = first != null && parseIso(d.today).difference(parseIso(first)).inDays >= 365;

  Medal m(String id, String emoji, String title, String howTo, String won, bool ok) => Medal(id, emoji, title, ok ? won : howTo, ok);
  return [
    m('desafio1', '🎯', 'Primeiro desafio', 'Concluam um desafio do mês.', 'Vocês concluíram o primeiro desafio.', done >= 1),
    m('juntos', '🤝', 'No mesmo dia', 'Os dois aportam no mesmo dia.', 'Os dois aportaram no mesmo dia.', sameDay),
    m('desafio3', '🏅', 'Três desafios', 'Concluam 3 desafios.', '3 desafios concluídos.', done >= 3),
    m('volta', '💪', 'Volta por cima', 'Depois de um desafio que não deu, concluam o próximo.', 'Um desafio não deu, e o seguinte deu certo.', comeback),
    m('cartela', '🎟️', 'Cartela completa', 'Risquem todas as casas de uma cartela.', 'Uma cartela inteira riscada.', cartela),
    m('semanas10', '📅', '10 semanas', 'Guardem 10 semanas do desafio das 52 semanas.', '10 semanas guardadas.', weeksDone >= 10),
    m('aportes50', '💯', '50 aportes', 'Cheguem a 50 aportes no fundo.', '50 aportes no fundo.', aportes.length >= 50),
    m('semanas26', '🗓️', '26 semanas', 'Guardem 26 semanas do desafio das 52 semanas.', '26 semanas guardadas.', weeksDone >= 26),
    m('desafio10', '🏆', 'Dez desafios', 'Concluam 10 desafios.', '10 desafios concluídos.', done >= 10),
    m('ano', '🎂', 'Um ano de fundo', 'Completem um ano desde o primeiro aporte.', 'Um ano desde o primeiro aporte.', year),
    m('semanas52', '👑', '52 semanas', 'Guardem as 52 semanas do desafio.', 'O desafio das 52 semanas completo.', weeksDone >= 52),
  ];
}
