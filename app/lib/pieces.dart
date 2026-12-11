// "A viagem em pedaços": o orçamento da viagem dividido em pedaços (passagens, noites, refeições,
// dias de passeio e a folga), que ganham cor conforme o dinheiro garantido cobre cada um.
//
// O que já foi comprado pinta os pedaços do próprio grupo; o que passar do previsto não pinta outros.
// O dinheiro guardado e a moeda já trocada pintam o resto, nesta ordem: passagens, hospedagem,
// comida, passeios e folga.

import 'dart:math' as math;

import 'budget.dart';
import 'trip.dart';

enum PieceKind { flights, lodging, food, tours, margin }

/// Até quantos ícones um grupo mostra. Numa viagem longa, cada ícone passa a valer mais de um pedaço.
const maxPieceIcons = 30;

/// Um grupo de pedaços iguais: 2 passagens, 7 noites, 24 refeições...
class PieceGroup {
  final PieceKind kind;

  /// "Hospedagem", "Comida"...
  final String label;

  /// Um pedaço numa frase ("noite", "dia de passeios") e o plural da contagem ("noites", "dias").
  final String one, count;

  /// "a 3ª noite" ou "o 2º dia".
  final bool feminine;

  /// " para os dois" depois do nome do pedaço, quando faz sentido.
  final String suffix;

  /// Quantos pedaços o grupo tem.
  final int units;

  /// Na moeda da meta: total previsto, parte coberta por compras deste grupo e parte coberta no total.
  final double planned, paid, covered;

  const PieceGroup({
    required this.kind,
    required this.label,
    required this.one,
    required this.count,
    required this.feminine,
    this.suffix = '',
    required this.units,
    required this.planned,
    this.paid = 0,
    this.covered = 0,
  });

  /// Quanto vale um pedaço.
  double get unit => planned / units;

  /// Pedaços cobertos, com fração: 6,4 = seis inteiros e o sétimo com 40%.
  double get done => unit <= 0 ? 0 : math.min(units.toDouble(), covered / unit);

  /// Pedaços inteiros cobertos (6,9999999 conta como 7).
  int get whole => math.min(units, (done + 1e-6).floor());

  double get _eps => math.max(0.01, unit * 1e-6);
  bool get full => planned - covered <= _eps;

  /// Tudo o que o grupo prevê já foi comprado.
  bool get bought => paid > 0 && planned - paid <= _eps;

  /// Quantos pedaços cada ícone representa (1, ou mais numa viagem longa).
  int get perIcon => (units / maxPieceIcons).ceil();
  int get icons => (units / perIcon).ceil();

  /// Quanto de cada ícone está pintado, de 0 a 1, com [at] pedaços cobertos (sem [at], os de agora).
  List<double> fills([double? at]) {
    final d = at ?? done;
    final out = <double>[];
    for (var i = 0; i < icons; i++) {
      final start = i * perIcon;
      final size = math.min(perIcon, units - start);
      out.add(((d - start) / size).clamp(0.0, 1.0).toDouble());
    }
    return out;
  }

  /// "6 de 12 refeições", ou "40%" quando o grupo é um pedaço só.
  String get countText {
    if (units == 1) return '${(math.min(1.0, covered / planned) * 100 + 1e-6).floor()}%';
    return '$whole de $units $count';
  }

  /// O pedaço número [n] numa frase: "a 7ª refeição para os dois", "o 3º dia de passeios", "a folga para imprevistos".
  String nth(int n) {
    final article = feminine ? 'a' : 'o';
    if (units == 1) return '$article $one$suffix';
    return '$article $n${feminine ? 'ª' : 'º'} $one$suffix';
  }
}

class TripPieces {
  final List<PieceGroup> groups;
  const TripPieces(this.groups);

  bool get complete => groups.every((g) => g.full);

  /// O próximo pedaço a completar: o grupo, o número do pedaço e quanto falta para ele (na moeda da meta).
  ({PieceGroup group, int n, double missing})? get next {
    for (final g in groups) {
      if (g.full) continue;
      final n = math.min(g.units, g.whole + 1);
      return (group: g, n: n, missing: math.max(0.0, n * g.unit - g.covered));
    }
    return null;
  }
}

/// Monta os pedaços pelo orçamento [b]. [rate] = reais por 1 unidade da moeda da meta (1 em reais).
/// [paid] = quanto já foi comprado de cada grupo e [pool] = dinheiro guardado e moeda já trocada,
/// tudo na moeda da meta. Com [target] (o valor da meta), a folga é o que a meta tem além dos outros
/// grupos: assim os pedaços somam o valor da meta mesmo depois que a cotação das passagens muda.
TripPieces tripPieces(TripBudget b, double rate, {Map<PieceKind, double> paid = const {}, double pool = 0, double? target}) {
  final who = b.people == 1 ? '' : b.people == 2 ? ' para os dois' : ' para vocês';
  // 3 refeições por dia, enquanto couberem nos ícones; numa viagem longa, a comida conta por dia
  final meals = b.days * 3 <= maxPieceIcons;
  var margin = b.marginTotal(rate);
  if (target != null) {
    margin = math.max(0.0, target - b.subtotal(rate));
    // sem folga no orçamento, uma diferença pequena (cotação) não vira um grupo
    if (b.margin <= 0 && margin < target * 0.005) margin = 0;
  }
  final all = [
    PieceGroup(kind: PieceKind.flights, label: 'Passagens e seguro', one: 'passagem', count: 'passagens', feminine: true, units: b.people, planned: b.flightsIn(rate)),
    PieceGroup(kind: PieceKind.lodging, label: 'Hospedagem', one: 'noite', count: 'noites', feminine: true, units: b.nights, planned: b.lodgingTotal),
    meals
        ? PieceGroup(kind: PieceKind.food, label: 'Comida', one: 'refeição', count: 'refeições', feminine: true, suffix: who, units: b.days * 3, planned: b.foodTotal)
        : PieceGroup(kind: PieceKind.food, label: 'Comida', one: 'dia de comida', count: 'dias', feminine: false, suffix: who, units: b.days, planned: b.foodTotal),
    PieceGroup(kind: PieceKind.tours, label: 'Passeios e transporte', one: 'dia de passeios', count: 'dias', feminine: false, suffix: who, units: b.days, planned: b.toursTotal),
    PieceGroup(kind: PieceKind.margin, label: 'Folga para imprevistos', one: 'folga para imprevistos', count: '', feminine: true, units: 1, planned: margin),
  ];
  var left = math.max(0.0, pool);
  final groups = <PieceGroup>[];
  for (final g in all) {
    if (g.planned <= 0 || g.units <= 0) continue;
    final p = math.min(g.planned, math.max(0.0, paid[g.kind] ?? 0));
    final take = math.min(left, g.planned - p);
    left -= take;
    groups.add(PieceGroup(
      kind: g.kind,
      label: g.label,
      one: g.one,
      count: g.count,
      feminine: g.feminine,
      suffix: g.suffix,
      units: g.units,
      planned: g.planned,
      paid: p,
      covered: p + take,
    ));
  }
  return TripPieces(groups);
}

/// Os pedaços de uma viagem com orçamento. As compras pintam o próprio grupo (o seguro conta com as passagens
/// e "outro" com a folga); [saved] (o dinheiro guardado para a meta, na moeda dela) e a moeda já trocada pintam
/// o resto. Null sem orçamento ou sem cotação.
TripPieces? piecesOf(TripStatus trip, double saved) {
  final b = trip.goal.budget;
  final rate = trip.goal.currency == 'BRL' ? 1.0 : trip.rate;
  if (b == null || rate <= 0) return null;
  final paid = <PieceKind, double>{};
  var pool = saved;
  for (final p in trip.purchases) {
    final kind = switch (p.item) {
      'passagens' || 'seguro' => PieceKind.flights,
      'hospedagem' => PieceKind.lodging,
      'passeios' => PieceKind.tours,
      'outro' => PieceKind.margin,
      _ => null, // moeda trocada: continua livre para gastar lá
    };
    final v = trip.inGoal(p);
    if (kind == null) {
      pool += v;
    } else {
      paid[kind] = (paid[kind] ?? 0) + v;
    }
  }
  final pieces = tripPieces(b, rate, paid: paid, pool: pool, target: trip.goal.target);
  return pieces.groups.isEmpty ? null : pieces;
}
