// Cartela da viagem: casas de R$ 5 a R$ 50 que somam um extra escolhido. Cada aporte extra risca uma casa do mesmo valor.

import 'dart:math' as math;

import 'model.dart';

/// Valores das casas, em reais.
const cardValues = [5, 10, 15, 20, 25, 30, 40, 50];

/// Extra da cartela: de R$ 100 a R$ 1.500 (até umas 60 casas).
const cardMinReais = 100, cardMaxReais = 1500;

/// Casas (em centavos) que somam [totalReais] (arredondado para múltiplo de 5), misturando valores pequenos e grandes
/// em quantidades parecidas. Em ordem crescente, para achar fácil a casa do valor do aporte.
List<int> makeCard(int totalReais, {math.Random? random}) {
  final rnd = random ?? math.Random();
  final total = (totalReais.clamp(cardMinReais, cardMaxReais) / 5).round() * 5;
  final cells = <int>[];
  var left = total;
  var deck = <int>[];
  while (left > cardValues.last) {
    if (deck.isEmpty) deck = [...cardValues]..shuffle(rnd);
    final v = deck.removeLast();
    cells.add(v);
    left -= v;
  }
  // o resto (de R$ 5 a R$ 50) vira uma ou duas casas
  if (cardValues.contains(left)) {
    cells.add(left);
  } else if (left > 0) {
    final a = (left ~/ 2 ~/ 5) * 5; // 35 → 15 + 20; 45 → 20 + 25
    cells.addAll([a, left - a]);
  }
  cells.sort();
  return [for (final v in cells) v * 100];
}

/// Posição de uma casa livre com exatamente [cents] (a primeira), ou null.
int? freeCellFor(SavingsCard card, int cents) {
  for (var k = 0; k < card.cells.length; k++) {
    if (card.cells[k] == cents && !card.marks.containsKey(k)) return k;
  }
  return null;
}

/// Casa livre sorteada, ou null se a cartela já está completa.
int? drawCell(SavingsCard card, {math.Random? random}) {
  final free = [for (var k = 0; k < card.cells.length; k++) if (!card.marks.containsKey(k)) k];
  if (free.isEmpty) return null;
  return free[(random ?? math.Random()).nextInt(free.length)];
}
