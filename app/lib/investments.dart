// Outros investimentos: quanto vale cada um, calculado no celular a partir da Selic oficial.
// Sem IA e sem cotação de mercado: Selic, % do CDI e taxa fixa seguem a curva do título;
// moeda guardada vale a quantidade × a cotação de hoje; o tipo "outro" vale o último valor informado.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'calc.dart';
import 'model.dart';

/// Tipos, na ordem em que aparecem na tela.
const invKinds = <String, String>{
  'selic': 'Tesouro Selic',
  'cdi': 'CDB, LCI ou LCA',
  'pre': 'Prefixado',
  'moeda': 'Moeda estrangeira',
  'manual': 'Outro',
};

const invKindIcons = <String, IconData>{
  'selic': Icons.account_balance_outlined,
  'cdi': Icons.savings_outlined,
  'pre': Icons.lock_clock_outlined,
  'moeda': Icons.currency_exchange,
  'manual': Icons.edit_note,
};

/// Primeiro dia aceito nas aplicações calculadas (o servidor guarda a Selic desde então).
const invFirstDay = '2026-01-01';

/// CDI diário (% ao dia) a partir da Selic diária: o CDI fica cerca de 0,10 ponto ao ano abaixo da Selic.
double cdiDaily(double selicDailyPct) {
  final annual = math.pow(1 + selicDailyPct / 100, 252) - 1;
  final cdiAnnual = math.max(0.0, annual - 0.001);
  return (math.pow(1 + cdiAnnual, 1 / 252) - 1) * 100;
}

/// Taxa ao ano (% a.a.) equivalente a uma taxa diária em % ao dia, em 252 dias úteis.
double annualFromDaily(double dailyPct) => (math.pow(1 + dailyPct / 100, 252) - 1).toDouble();

/// Soma de duas fotos (mesma data).
Snapshot addSnapshots(Snapshot a, Snapshot b) =>
    Snapshot(b.date.isEmpty ? a.date : b.date, a.invested + b.invested, a.gross + b.gross, a.tax + b.tax, a.contributed + b.contributed);

class Investments {
  final List<Investment> list;
  final List<InvMove> moves; // ordenados por data e id
  final List<SelicDay> selicDays;
  final SelicIndex selic;
  final String today;
  final double? Function(String code) rate;
  final _indexes = <String, SelicIndex>{};
  final _portfolios = <int, Portfolio>{};
  final _byInv = <int, List<InvMove>>{};

  Investments(this.list, List<InvMove> moves, this.selicDays, this.selic, this.today, this.rate)
      : moves = [...moves]..sort((a, b) {
            final c = a.date.compareTo(b.date);
            return c != 0 ? c : a.id.compareTo(b.id);
          }) {
    for (final m in this.moves) {
      (_byInv[m.investmentId] ??= []).add(m);
    }
  }

  bool get isEmpty => list.isEmpty;

  List<InvMove> movesOf(Investment inv) => _byInv[inv.id] ?? const [];

  List<Investment> of(int personId) => list.where((i) => i.personId == personId).toList();

  /// Índice de rendimento: a própria Selic, um % do CDI ou a taxa fixa, nos dias úteis do calendário da Selic.
  SelicIndex _index(Investment inv) {
    switch (inv.kind) {
      case 'cdi':
        final pct = (inv.rate ?? 100) / 100;
        return _indexes.putIfAbsent('cdi:$pct', () => SelicIndex([for (final d in selicDays) SelicDay(d.date, cdiDaily(d.rate) * pct)]));
      case 'pre':
        final daily = (math.pow(1 + (inv.rate ?? 0) / 100, 1 / 252) - 1).toDouble() * 100;
        return _indexes.putIfAbsent('pre:${inv.rate}', () => SelicIndex([for (final d in selicDays) SelicDay(d.date, daily)]));
      default:
        return selic;
    }
  }

  Portfolio _portfolio(Investment inv) => _portfolios.putIfAbsent(
        inv.id,
        () => Portfolio([
          for (final m in movesOf(inv))
            if (m.type != 'valor')
              Movement(id: m.id, personId: inv.personId, date: m.date, type: m.type == 'aplicacao' ? MoveType.aporte : MoveType.saque, cents: m.cents),
        ], _index(inv), today),
      );

  /// Unidades da moeda guardadas em [date] (tipo moeda).
  double quantityAt(Investment inv, String date) {
    var q = 0.0;
    for (final m in movesOf(inv)) {
      if (m.date.compareTo(date) > 0) break;
      if (m.type == 'aplicacao') q += m.quantity ?? 0;
      if (m.type == 'resgate') q -= m.quantity ?? 0;
    }
    return math.max(0.0, q);
  }

  /// Último valor informado (tipo manual), ou null.
  InvMove? lastValue(Investment inv) => movesOf(inv).where((m) => m.type == 'valor').lastOrNull;

  /// Quanto o investimento vale em [date].
  Snapshot valueAt(Investment inv, String date) {
    var contributed = 0.0, invested = 0.0;
    for (final m in movesOf(inv)) {
      if (m.date.compareTo(date) > 0) break;
      if (m.type == 'aplicacao') {
        contributed += m.amount;
        invested += m.amount;
      } else if (m.type == 'resgate') {
        invested -= m.amount;
      }
    }
    invested = math.max(0.0, invested);
    switch (inv.kind) {
      case 'selic':
      case 'cdi':
      case 'pre':
        final s = _portfolio(inv).snapshot(date);
        return Snapshot(date, s.invested, s.gross, inv.taxFree ? 0 : s.tax, s.contributed);
      case 'moeda':
        final r = rate(inv.currency ?? '');
        // sem cotação, mostra quanto custou (melhor que zero)
        final gross = r == null ? invested : quantityAt(inv, date) * r;
        return Snapshot(date, invested, gross, 0, contributed);
      default:
        // manual: último valor informado, mais o que entrou e menos o que saiu depois dele
        var gross = 0.0;
        for (final m in movesOf(inv)) {
          if (m.date.compareTo(date) > 0) break;
          gross = switch (m.type) { 'valor' => m.amount, 'aplicacao' => gross + m.amount, _ => gross - m.amount };
        }
        return Snapshot(date, invested, math.max(0.0, gross), 0, contributed);
    }
  }

  Snapshot now(Investment inv) => valueAt(inv, today);

  /// Soma dos investimentos de uma pessoa, de uma meta, ou de todos.
  Snapshot totalAt(String date, {int? personId, int? goalId}) {
    var t = Snapshot(date, 0, 0, 0, 0);
    for (final inv in list) {
      if (personId != null && inv.personId != personId) continue;
      if (goalId != null && inv.goalId != goalId) continue;
      t = addSnapshots(t, valueAt(inv, date));
    }
    return t;
  }

  /// Evolução mês a mês de um investimento (do primeiro registro até hoje).
  List<Snapshot> monthly(Investment inv) {
    final ms = movesOf(inv);
    if (ms.isEmpty) return const [];
    final first = parseIso(ms.first.date), end = parseIso(today);
    final out = <Snapshot>[];
    var y = first.year, mo = first.month;
    while (true) {
      final monthEnd = DateTime.utc(y, mo + 1, 0);
      out.add(valueAt(inv, monthEnd.isAfter(end) ? today : isoDate(monthEnd)));
      if (!monthEnd.isBefore(end)) break;
      mo++;
      if (mo > 12) {
        mo = 1;
        y++;
      }
    }
    return out;
  }

  /// Aplicado − resgatado entre [from] (exclusive) e [to] (inclusive), de uma pessoa ou de todos.
  double netFlow(String from, String to, {int? personId}) {
    var v = 0.0;
    for (final inv in list) {
      if (personId != null && inv.personId != personId) continue;
      for (final m in movesOf(inv)) {
        if (m.date.compareTo(from) <= 0 || m.date.compareTo(to) > 0) continue;
        if (m.type == 'aplicacao') v += m.amount;
        if (m.type == 'resgate') v -= m.amount;
      }
    }
    return v;
  }
}
