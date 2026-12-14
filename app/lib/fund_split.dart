// Divisão do fundo entre as metas: cada meta conta só com a sua parte do dinheiro, sem contar o mesmo real duas vezes.
// Por ordem (a primeira meta enche antes da próxima) ou por porcentagem do fundo.
// Meta de uma pessoa só usa o dinheiro dela; meta do casal usa o dos dois.

import 'dart:convert';
import 'dart:math' as math;

enum SplitMode { ordem, porcentagem }

/// Escolha do casal, guardada no servidor (config 'divisao_metas'). Padrão: por ordem de prazo.
class SplitConfig {
  final SplitMode mode;

  /// Ids das metas na ordem escolhida. As que não estão aqui vão depois, pelo prazo.
  final List<int> order;

  /// Porcentagem do fundo de cada meta (0 a 100). Meta sem porcentagem fica com 0.
  final Map<int, double> pct;
  const SplitConfig({this.mode = SplitMode.ordem, this.order = const [], this.pct = const {}});

  factory SplitConfig.parse(String? raw) {
    if (raw == null || raw.isEmpty) return const SplitConfig();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return SplitConfig(
        mode: j['modo'] == 'porcentagem' ? SplitMode.porcentagem : SplitMode.ordem,
        order: [for (final x in (j['ordem'] as List? ?? const [])) (x as num).toInt()],
        pct: {for (final e in ((j['pct'] as Map?) ?? const {}).entries) int.parse('${e.key}'): (e.value as num).toDouble()},
      );
    } catch (_) {
      return const SplitConfig();
    }
  }

  SplitConfig copyWithMode(SplitMode m) => SplitConfig(mode: m, order: order, pct: pct);

  Map<String, Object> toJson() => {
    'modo': mode == SplitMode.porcentagem ? 'porcentagem' : 'ordem',
    'ordem': order,
    'pct': pct.map((k, v) => MapEntry('$k', v)),
  };
}

/// Uma meta na divisão: o que ainda precisa vir do fundo (o alvo menos o que já foi comprado
/// ou está em outros investimentos marcados para ela).
class SplitGoal {
  final int id;
  final int? personId; // null = do casal
  final String deadline; // AAAA-MM (meta sem prazo: 9999-12, depois de todas)
  final double need;
  /// Pausa: dos meses [pausedFrom] até antes de [pausedUntil], a meta fica só com [pausedCap] (não recebe dinheiro novo).
  final String? pausedFrom, pausedUntil;
  final double pausedCap;

  /// Meta secreta (só o celular da dona conhece): fica com o que sobra do dinheiro da dona depois das outras metas,
  /// para a divisão das outras sair igual nos dois celulares.
  final bool secret;
  const SplitGoal(this.id, this.personId, this.deadline, this.need,
      {this.pausedFrom, this.pausedUntil, this.pausedCap = 0, this.secret = false});

  /// O que a meta pode receber do fundo no mês [month] (AAAA-MM; null: sem olhar a pausa).
  double needIn(String? month) {
    final from = pausedFrom, until = pausedUntil;
    final paused = month != null && from != null && until != null && from.compareTo(month) <= 0 && month.compareTo(until) < 0;
    return paused ? math.min(need, pausedCap) : need;
  }
}

/// AAAA-MM daqui a [n] meses.
String addMonths(String ym, int n) {
  final t = int.parse(ym.substring(0, 4)) * 12 + int.parse(ym.substring(5, 7)) - 1 + n;
  return '${t ~/ 12}-${(t % 12 + 1).toString().padLeft(2, '0')}';
}

class FundSplit {
  final Map<int, double> byGoal;

  /// O que nenhuma meta usa (todas já têm o que precisam, ou ficou fora das porcentagens), por pessoa.
  final Map<int, double> freeByPerson;
  const FundSplit(this.byGoal, this.freeByPerson);

  double of(int goalId) => byGoal[goalId] ?? 0;
  double get free => freeByPerson.values.fold(0.0, (a, b) => a + b);
}

/// Ordem em que as metas enchem: a escolhida pelo casal; as que não estão nela vão depois, pelo prazo.
List<SplitGoal> orderedGoals(List<SplitGoal> goals, List<int> order) {
  int rank(SplitGoal g) {
    final i = order.indexOf(g.id);
    return i < 0 ? order.length : i;
  }

  return [...goals]..sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    if (r != 0) return r;
    final d = a.deadline.compareTo(b.deadline);
    return d != 0 ? d : a.id.compareTo(b.id);
  });
}

/// Divide o dinheiro de cada pessoa no fundo ([pools]: id da pessoa → valor) entre as metas, no mês [month]
/// (AAAA-MM; uma meta pausada nesse mês fica só com a parte que tinha ao pausar).
FundSplit splitFund(List<SplitGoal> goals, Map<int, double> pools, SplitConfig cfg, {String? month}) {
  // metas secretas por último, pelo prazo, só com a sobra: o celular da outra pessoa não as conhece e precisa
  // chegar na mesma divisão das metas que vê
  if (goals.any((g) => g.secret)) {
    final open = splitFund([for (final g in goals) if (!g.secret) g], pools, cfg, month: month);
    final hidden = splitFund([for (final g in goals) if (g.secret) SplitGoal(g.id, g.personId, g.deadline, g.need,
        pausedFrom: g.pausedFrom, pausedUntil: g.pausedUntil, pausedCap: g.pausedCap)], open.freeByPerson, const SplitConfig(), month: month);
    return FundSplit({...open.byGoal, ...hidden.byGoal}, hidden.freeByPerson);
  }
  final avail = {for (final e in pools.entries) e.key: math.max(0.0, e.value)};
  final out = <int, double>{for (final g in goals) g.id: 0};
  final need = {for (final g in goals) g.id: g.needIn(month)};

  /// Tira [amount] do dinheiro de quem pode pagar a meta (o dono, ou os dois na proporção do que cada um tem livre).
  void take(SplitGoal g, double amount) {
    if (amount <= 0) return;
    out[g.id] = out[g.id]! + amount;
    if (g.personId != null) {
      avail[g.personId!] = (avail[g.personId] ?? 0) - amount;
      return;
    }
    final sum = avail.values.fold(0.0, (a, b) => a + b);
    if (sum <= 0) return;
    for (final p in avail.keys.toList()) {
      avail[p] = avail[p]! - amount * avail[p]! / sum;
    }
  }

  double room(SplitGoal g) {
    final have = g.personId != null ? (avail[g.personId] ?? 0) : avail.values.fold(0.0, (a, b) => a + b);
    return math.max(0.0, math.min(need[g.id]! - out[g.id]!, have));
  }

  if (cfg.mode == SplitMode.ordem) {
    for (final g in orderedGoals(goals, cfg.order)) {
      take(g, room(g));
    }
  } else {
    // Cada meta recebe a sua porcentagem do fundo. A parte que uma meta não precisa (ou que a pessoa dona dela
    // não tem) vai para as outras, na mesma proporção. Porcentagens que não somam 100% deixam o resto livre.
    final total = avail.values.fold(0.0, (a, b) => a + b);
    final w = {for (final g in goals) g.id: math.max(0.0, cfg.pct[g.id] ?? 0)};
    final sumW = w.values.fold(0.0, (a, b) => a + b);
    var left = total * math.min(1.0, sumW / 100);
    var active = goals.where((g) => w[g.id]! > 0 && need[g.id]! > 0).toList();
    for (var round = 0; round < 60 && left > 1e-6 && active.isNotEmpty; round++) {
      final wSum = active.fold(0.0, (a, g) => a + w[g.id]!);
      final shares = {for (final g in active) g.id: left * w[g.id]! / wSum};
      var given = 0.0;
      // metas de uma pessoa primeiro: as do casal usam o dinheiro que sobra dos dois
      for (final g in [...active.where((g) => g.personId != null), ...active.where((g) => g.personId == null)]) {
        final give = math.min(shares[g.id]!, room(g));
        take(g, give);
        given += give;
      }
      left -= given;
      active = active.where((g) => room(g) > 1e-6).toList();
      if (given <= 1e-9) break;
    }
  }
  return FundSplit(out, {for (final e in avail.entries) e.key: math.max(0.0, e.value)});
}

/// O fundo daqui a [months] meses, com cada pessoa aportando [monthly] por mês e rendendo [i] ao mês, já dividido entre
/// as metas (no mês certo, para as pausas valerem; [start]: o mês de agora, AAAA-MM).
FundSplit splitAfter(
  List<SplitGoal> goals,
  Map<int, double> pools,
  Map<int, double> monthly,
  double i,
  SplitConfig cfg,
  int months, {
  String? start,
}) {
  final p = <int, double>{...pools};
  for (final k in monthly.keys) {
    p[k] = p[k] ?? 0;
  }
  for (var n = 0; n < months; n++) {
    for (final k in p.keys.toList()) {
      p[k] = p[k]! * (1 + i) + (monthly[k] ?? 0);
    }
  }
  return splitFund(goals, p, cfg, month: start == null ? null : addMonths(start, months));
}

/// Em quantos meses cada meta chega no que precisa, com o fundo rendendo [i] ao mês e cada pessoa aportando
/// [monthly] (id → valor por mês) e o [extra] de agora (id → valor). null = não chega em 50 anos.
/// [start]: o mês de agora (AAAA-MM), para as pausas valerem só nos meses delas.
Map<int, int?> forecastSplit(
  List<SplitGoal> goals,
  Map<int, double> pools,
  Map<int, double> monthly,
  double i,
  SplitConfig cfg, {
  Map<int, double> extra = const {},
  int maxMonths = 600,
  String? start,
}) {
  final out = <int, int?>{for (final g in goals) g.id: g.need <= 0 ? 0 : null};
  final p = <int, double>{...pools};
  for (final k in {...monthly.keys, ...extra.keys}) {
    p[k] = (p[k] ?? 0) + (extra[k] ?? 0);
  }
  final pending = {for (final g in goals) if (g.need > 0) g.id: g};
  for (var n = 0; n <= maxMonths && pending.isNotEmpty; n++) {
    final s = splitFund(goals, p, cfg, month: start == null ? null : addMonths(start, n));
    pending.removeWhere((id, g) {
      final done = s.of(id) >= g.need - 0.005;
      if (done) out[id] = n;
      return done;
    });
    for (final k in p.keys.toList()) {
      p[k] = p[k]! * (1 + i) + (monthly[k] ?? 0);
    }
  }
  return out;
}
