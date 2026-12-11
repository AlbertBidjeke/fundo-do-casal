// "Isso equivale a…": um valor em reais traduzido em pedaços da próxima viagem
// (noites de hotel, refeições, dias de passeio), pelo orçamento que vocês montaram na meta.

import 'dart:math' as math;

import 'calc.dart';
import 'currency.dart';
import 'destination.dart';
import 'model.dart';
import 'state.dart';

/// A viagem com orçamento mais próxima que ainda não aconteceu (no Brasil ou fora), ou null.
Goal? budgetTrip(AppData d) {
  Goal? best;
  var bestDays = 1 << 30;
  for (final g in d.goals) {
    final b = g.budget;
    if (b == null || (b.lodging <= 0 && b.food <= 0 && b.tours <= 0)) continue;
    final days = daysBetween(d.today, tripStart(g));
    if (days < 0) continue;
    if (days < bestDays) {
      best = g;
      bestDays = days;
    }
  }
  return best;
}

/// "2 refeições para os dois no Chile" (sem o verbo), ou null sem viagem com orçamento.
/// Entre as medidas que dão um número bom (de 1 a 30), [random] escolhe uma para variar.
/// Valores pequenos demais (menos de [min] da menor medida) ficam sem frase.
String? tripEquivalent(AppState s, double brl, {math.Random? random, double min = 0.5}) {
  final d = s.data;
  if (d == null || brl <= 0) return null;
  final g = budgetTrip(d);
  if (g == null) return null;
  final b = g.budget!;
  final rate = g.currency == 'BRL' ? 1.0 : s.rate(g.currency);
  if (rate == null || rate <= 0) return null;
  final v = brl / rate; // na moeda da meta, como o orçamento
  final who = b.people == 1 ? '' : b.people == 2 ? ' para os dois' : ' para vocês';
  final options = <(String, String, double)>[
    if (b.lodging > 0) ('noite de hotel', 'noites de hotel', b.lodging),
    if (b.food > 0) ('refeição$who', 'refeições$who', b.food * b.people / 3),
    if (b.food > 0) ('dia de comida$who', 'dias de comida$who', b.food * b.people),
    if (b.tours > 0) ('dia de passeios$who', 'dias de passeios$who', b.tours * b.people),
  ];
  if (options.isEmpty) return null;
  final counts = [for (final o in options) (o, v / o.$3)];
  final good = counts.where((c) => c.$2 >= 1 && c.$2 <= 30).toList();
  final (o, n) = good.isNotEmpty
      ? good[(random ?? math.Random()).nextInt(good.length)]
      : counts.reduce((a, c) => (a.$2 < 1 ? c.$2 > a.$2 : c.$2 < a.$2) ? c : a); // o mais perto de 1 a 30
  if (n < min) return null;
  final country = tripCountry(g);
  final where = country == null ? 'na viagem' : inCountry(country);
  return '${_count(n)} ${n < 2 ? o.$1 : o.$2} $where';
}

/// 0,4 / 1,3 / 12 (até 10 com uma casa; o ",0" some).
String _count(double n) {
  if (n >= 10) return numberBr(n.roundToDouble(), 0);
  final r = (n * 10).round() / 10;
  return r == r.roundToDouble() ? numberBr(r, 0) : numberBr(r, 1);
}
