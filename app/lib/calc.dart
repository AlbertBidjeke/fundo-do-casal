// Cálculos do Fundo do Casal. Sem IA: só aritmética sobre os registros.
//
// Tesouro Reserva: rende a Selic e não tem marcação a mercado. O valor de cada
// aporte é o valor aplicado corrigido pela Selic diária (série 11 do Banco
// Central) a partir do primeiro dia útil depois da aplicação.

import 'dart:math' as math;

import 'model.dart';

/// Datas no formato AAAA-MM-DD comparam bem como texto.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime parseIso(String s) => DateTime.utc(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), int.parse(s.substring(8, 10)));
int daysBetween(String a, String b) => parseIso(b).difference(parseIso(a)).inDays;

/// Fator acumulado da Selic: F[i] = produto de (1 + taxa/100) até o dia i.
class SelicIndex {
  final List<String> dates;
  final List<double> cum;
  SelicIndex._(this.dates, this.cum);

  factory SelicIndex(List<SelicDay> days) {
    final sorted = [...days]..sort((a, b) => a.date.compareTo(b.date));
    final dates = <String>[];
    final cum = <double>[];
    var f = 1.0;
    for (final d in sorted) {
      f *= 1 + d.rate / 100;
      dates.add(d.date);
      cum.add(f);
    }
    return SelicIndex._(dates, cum);
  }

  bool get isEmpty => dates.isEmpty;
  String? get lastDate => dates.isEmpty ? null : dates.last;

  /// Fator acumulado até o fim do dia [d] (inclui a taxa de [d], se for dia útil).
  double _upTo(String d) {
    var lo = 0, hi = dates.length - 1, ans = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (dates[mid].compareTo(d) <= 0) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans < 0 ? 1.0 : cum[ans];
  }

  /// Quanto R$ 1 aplicado em [from] vale em [to]: taxas dos dias úteis depois de [from] até [to].
  double factor(String from, String to) {
    if (to.compareTo(from) <= 0) return 1.0;
    return _upTo(to) / _upTo(from);
  }

  /// Rendimento mensal esperado: média dos últimos 21 dias úteis, levada a 21 dias (um mês útil).
  double expectedMonthlyRate() {
    if (dates.length < 2) return 0.0;
    final n = math.min(21, dates.length - 1);
    final daily = math.pow(cum.last / cum[cum.length - 1 - n], 1 / n) - 1;
    return math.pow(1 + daily, 21) - 1;
  }
}

/// Tabela regressiva do IR (renda fixa / Tesouro), pelo tempo de cada aporte.
double irRate(int days) {
  if (days <= 180) return 0.225;
  if (days <= 360) return 0.20;
  if (days <= 720) return 0.175;
  return 0.15;
}

/// IOF regressivo sobre o rendimento nos primeiros 30 dias (dia 1 = 96%, dia 30 = 0%).
const _iof = [96, 93, 90, 86, 83, 80, 76, 73, 70, 66, 63, 60, 56, 53, 50, 46, 43, 40, 36, 33, 30, 26, 23, 20, 16, 13, 10, 6, 3, 0];
double iofRate(int days) {
  if (days <= 0) return 0.96;
  if (days >= 30) return 0.0;
  return _iof[days - 1] / 100;
}

/// Uma "parcela" de um aporte ainda aplicada (saques consomem as mais antigas primeiro).
class _Lot {
  final int personId;
  final String date;
  final double principal; // R$
  double remaining = 1.0; // fração ainda aplicada
  _Lot(this.personId, this.date, this.principal);
}

/// Foto do patrimônio numa data.
class Snapshot {
  final String date;
  final double invested; // aportes - saques (R$)
  final double gross; // quanto vale hoje (R$)
  final double tax; // IR + IOF estimados se sacar tudo (R$)
  final double contributed; // soma de todos os aportes, sem descontar saques (R$)
  final double unrealized; // rendimento do dinheiro que ainda está no fundo: a base do imposto estimado (R$)
  const Snapshot(this.date, this.invested, this.gross, this.tax, [double? contributed, this.unrealized = 0]) : contributed = contributed ?? invested;
  double get net => gross - tax;
  double get earnings => gross - invested;

  /// Rendimento sobre tudo o que já foi aportado. Sobre "aportes − saques" a conta distorce depois de um saque grande
  /// (ex.: pagar o hotel com o fundo deixa pouco "colocado" e o rendimento pareceria de 77%).
  double get earningsPct => contributed <= 0 ? 0 : earnings / contributed;
  static const zero = Snapshot('', 0, 0, 0);
}

class PersonShare {
  final int personId;
  final double shares;
  final double value;
  const PersonShare(this.personId, this.shares, this.value);
}

class FundState {
  final double shareValue; // valor da fatia (R$)
  final double totalShares;
  final Map<int, PersonShare> byPerson;
  const FundState(this.shareValue, this.totalShares, this.byPerson);
  double get total => byPerson.values.fold(0.0, (a, b) => a + b.value);
  double pct(int personId) => total <= 0 ? 0 : (byPerson[personId]?.value ?? 0) / total;
}

class Portfolio {
  final List<Movement> movements; // todos, de todas as pessoas
  final SelicIndex selic;
  final String today;

  Portfolio(List<Movement> movements, this.selic, this.today)
      : movements = [...movements]..sort((a, b) {
            final c = a.date.compareTo(b.date);
            return c != 0 ? c : a.id.compareTo(b.id);
          });

  /// Reproduz os movimentos até [date] (inclusive) e devolve as parcelas aplicadas.
  List<_Lot> _lotsAt(String date, {int? personId}) {
    final lots = <_Lot>[];
    for (final m in movements) {
      if (m.date.compareTo(date) > 0) break;
      if (personId != null && m.personId != personId) continue;
      if (m.type == MoveType.aporte) {
        lots.add(_Lot(m.personId, m.date, m.amount));
      } else if (m.type == MoveType.saque) {
        var left = m.amount;
        for (final l in lots) {
          if (left <= 0) break;
          if (l.personId != m.personId || l.remaining <= 0) continue;
          final value = l.principal * l.remaining * selic.factor(l.date, m.date);
          final take = math.min(value, left);
          l.remaining -= take / (l.principal * selic.factor(l.date, m.date));
          if (l.remaining < 1e-9) l.remaining = 0;
          left -= take;
        }
      }
    }
    return lots;
  }

  Snapshot snapshot(String date, {int? personId}) {
    var invested = 0.0, contributed = 0.0;
    for (final m in movements) {
      if (m.date.compareTo(date) > 0) break;
      if (personId != null && m.personId != personId) continue;
      if (m.type == MoveType.aporte) contributed += m.amount;
      if (m.type == MoveType.aporte) invested += m.amount;
      if (m.type == MoveType.saque) invested -= m.amount;
    }
    var gross = 0.0, tax = 0.0, open = 0.0;
    for (final l in _lotsAt(date, personId: personId)) {
      if (l.remaining <= 0) continue;
      final base = l.principal * l.remaining;
      final value = base * selic.factor(l.date, date);
      final earn = math.max(0.0, value - base);
      final days = daysBetween(l.date, date);
      final iof = earn * iofRate(days);
      final ir = (earn - iof) * irRate(days);
      gross += value;
      tax += iof + ir;
      open += earn;
    }
    return Snapshot(date, math.max(0.0, invested), gross, tax, contributed, open);
  }

  Snapshot now({int? personId}) => snapshot(today, personId: personId);

  /// Imposto (IR + IOF) de sacar [gross] reais em [date] (hoje, se omitido) do dinheiro de [personId]: sai das
  /// parcelas mais antigas primeiro, como nos saques registrados. O que passa do que a pessoa tem não conta.
  double withdrawTax(double gross, {required int personId, String? date}) {
    final at = date ?? today;
    var left = gross, tax = 0.0;
    for (final l in _lotsAt(at, personId: personId)) {
      if (left <= 1e-9) break;
      if (l.remaining <= 0) continue;
      final base = l.principal * l.remaining;
      final value = base * selic.factor(l.date, at);
      if (value <= 0) continue;
      final share = math.min(1.0, left / value);
      final earn = math.max(0.0, value - base) * share;
      final days = daysBetween(l.date, at);
      final iof = earn * iofRate(days);
      tax += iof + (earn - iof) * irRate(days);
      left -= value * share;
    }
    return tax;
  }

  /// Evolução mês a mês: um ponto no fim de cada mês, do primeiro aporte até hoje.
  List<Snapshot> monthly({int? personId}) {
    final mine = movements.where((m) => personId == null || m.personId == personId).toList();
    if (mine.isEmpty) return [];
    final first = parseIso(mine.first.date);
    final end = parseIso(today);
    final out = <Snapshot>[];
    var y = first.year, mo = first.month;
    while (true) {
      final monthEnd = DateTime.utc(y, mo + 1, 0);
      final d = monthEnd.isAfter(end) ? today : isoDate(monthEnd);
      out.add(snapshot(d, personId: personId));
      if (!monthEnd.isBefore(end)) break;
      mo++;
      if (mo > 12) {
        mo = 1;
        y++;
      }
    }
    return out;
  }

  /// Fundo do casal: cada aporte compra fatias pelo valor do dia; saques devolvem fatias.
  FundState fund() {
    final shares = <int, double>{};
    var total = 0.0;
    for (final m in movements) {
      if (m.type == MoveType.pulo) continue;
      final before = _grossBefore(m);
      final value = total <= 0 ? 1.0 : before / total;
      final delta = m.amount / value;
      if (m.type == MoveType.aporte) {
        shares[m.personId] = (shares[m.personId] ?? 0) + delta;
        total += delta;
      } else {
        final have = shares[m.personId] ?? 0;
        final d = math.min(have, delta);
        shares[m.personId] = have - d;
        total -= d;
      }
    }
    final gross = snapshot(today).gross;
    final shareValue = total <= 0 ? 1.0 : gross / total;
    return FundState(shareValue, total, {
      for (final e in shares.entries) e.key: PersonShare(e.key, e.value, e.value * shareValue),
    });
  }

  /// Patrimônio de todos logo antes do movimento [m] (movimentos anteriores, valor na data de m).
  double _grossBefore(Movement m) {
    var gross = 0.0;
    final lots = <_Lot>[];
    for (final x in movements) {
      if (identical(x, m)) break;
      if (x.type == MoveType.aporte) lots.add(_Lot(x.personId, x.date, x.amount));
      if (x.type == MoveType.saque) {
        var left = x.amount;
        for (final l in lots) {
          if (left <= 0) break;
          if (l.personId != x.personId || l.remaining <= 0) continue;
          final f = selic.factor(l.date, x.date);
          final take = math.min(l.principal * l.remaining * f, left);
          l.remaining -= take / (l.principal * f);
          left -= take;
        }
      }
    }
    for (final l in lots) {
      gross += l.principal * l.remaining * selic.factor(l.date, m.date);
    }
    return gross;
  }

  /// Meses seguidos com aporte, contando do mês atual (ou do anterior, se este ainda não teve).
  /// [asOf]: conta como se hoje fosse essa data (para o resumo de meses passados).
  int streak({int? personId, bool both = false, List<int> people = const [], String? asOf}) {
    bool monthHas(int y, int m, int pid) => movements.any((x) =>
        x.personId == pid && x.type == MoveType.aporte && parseIso(x.date).year == y && parseIso(x.date).month == m);
    bool ok(int y, int m) {
      if (both) return people.isNotEmpty && people.every((p) => monthHas(y, m, p));
      return monthHas(y, m, personId!);
    }

    final t = parseIso(asOf ?? today);
    var y = t.year, m = t.month;
    if (!ok(y, m)) {
      m--;
      if (m == 0) {
        m = 12;
        y--;
      }
    }
    var n = 0;
    while (ok(y, m)) {
      n++;
      m--;
      if (m == 0) {
        m = 12;
        y--;
      }
    }
    return n;
  }
}

/* ------------------------------------------------------------------ metas */

enum GoalStatus { noRitmo, umPoucoAtras, precisaReforcar, concluida, pausada, semPrazo }

class GoalProgress {
  final double current;
  final double target;
  final int monthsLeft;
  final double monthlyNeeded;
  final GoalStatus status;
  /// Onde deveriam estar hoje pelo plano (linha reta do valor na criação até a meta no prazo).
  /// null quando não faz sentido marcar: meta recém-criada, concluída ou com o prazo vencido.
  final double? planned;
  const GoalProgress(this.current, this.target, this.monthsLeft, this.monthlyNeeded, this.status, {this.planned});
  double get pct => target <= 0 ? 0 : math.min(1.0, current / target);
  double? get plannedPct => planned == null || target <= 0 ? null : (planned! / target).clamp(0.0, 1.0);
}

/// Meses inteiros de [from] (AAAA-MM-DD) até o fim do mês [deadline] (AAAA-MM).
int monthsUntil(String from, String deadline) {
  final f = parseIso(from);
  final y = int.parse(deadline.substring(0, 4)), m = int.parse(deadline.substring(5, 7));
  return (y - f.year) * 12 + (m - f.month);
}

/// Aporte mensal para chegar em [target] em [n] meses, rendendo [i] ao mês, partindo de [current].
double monthlyContribution(double current, double target, int n, double i) {
  if (n <= 0) return math.max(0, target - current);
  final grow = math.pow(1 + i, n).toDouble();
  final need = target - current * grow;
  if (need <= 0) return 0;
  if (i.abs() < 1e-12) return need / n;
  return need * i / (grow - 1);
}

/// [deadline] null: meta sem prazo. [pausedUntil]: a meta está pausada e volta nesse mês (AAAA-MM); o quanto por mês
/// é o que ela vai pedir quando voltar, do mês da volta até o prazo.
GoalProgress goalProgress({
  required double current,
  required double target,
  required String? deadline,
  required String createdOn,
  required double valueAtCreation,
  required String today,
  required double monthlyRate,
  String? pausedUntil,
}) {
  if (current >= target) return GoalProgress(current, target, deadline == null ? 0 : math.max(0, monthsUntil(today, deadline)), 0, GoalStatus.concluida);
  if (pausedUntil != null) {
    final left = deadline == null ? 0 : math.max(0, monthsUntil('$pausedUntil-01', deadline) + 1);
    return GoalProgress(current, target, left, deadline == null ? 0 : monthlyContribution(current, target, left, monthlyRate), GoalStatus.pausada);
  }
  if (deadline == null) return GoalProgress(current, target, 0, 0, GoalStatus.semPrazo);
  final left = math.max(0, monthsUntil(today, deadline));
  final needed = monthlyContribution(current, target, left, monthlyRate);
  final total = math.max(1, monthsUntil(createdOn, deadline));
  final elapsed = math.min(total, math.max(0, monthsUntil(createdOn, today)));
  final planned = valueAtCreation + (target - valueAtCreation) * elapsed / total;
  final status = elapsed == 0 || current >= planned
      ? GoalStatus.noRitmo
      : current >= planned * 0.9
          ? GoalStatus.umPoucoAtras
          : GoalStatus.precisaReforcar;
  return GoalProgress(current, target, left, needed, status, planned: elapsed == 0 || elapsed >= total ? null : planned);
}

/// Ritmo dos aportes: a média por mês desde o dia 1 de dois meses atrás (o mês que corre conta, mesmo pela metade).
/// Só aportes; [personId] null: o casal.
double recentPace(List<Movement> moves, String today, {int? personId}) {
  final t = parseIso(today);
  final from = isoDate(DateTime.utc(t.year, t.month - 2, 1));
  return moves
          .where((m) => m.type == MoveType.aporte && (personId == null || m.personId == personId) && m.date.compareTo(from) >= 0)
          .fold(0.0, (a, m) => a + m.amount) /
      3;
}

/// Simulador "e se": em quantos meses [current] chega a [target] aportando [monthly] por mês.
/// null = não chega em 50 anos.
int? monthsToReach(double current, double target, double monthly, double i, {double extra = 0}) {
  var v = current + extra;
  for (var n = 0; n <= 600; n++) {
    if (v >= target) return n;
    v = v * (1 + i) + monthly;
  }
  return null;
}

/// Projeção mês a mês, separando o que sai do bolso e o que rende.
List<({double invested, double total})> project(double current, double monthly, double i, int months, {double extra = 0}) {
  var v = current + extra, inv = current + extra;
  final out = [(invested: inv, total: v)];
  for (var n = 0; n < months; n++) {
    v = v * (1 + i) + monthly;
    inv += monthly;
    out.add((invested: inv, total: v));
  }
  return out;
}
