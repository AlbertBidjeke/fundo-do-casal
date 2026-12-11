import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/savings_card.dart';

void main() {
  test('as casas somam o extra escolhido, todas de R\$ 5 a R\$ 50, em ordem crescente', () {
    for (final total in [100, 105, 135, 145, 500, 777, 1000, 1500]) {
      for (var seed = 0; seed < 30; seed++) {
        final cells = makeCard(total, random: math.Random(seed));
        final expected = (total / 5).round() * 5 * 100;
        expect(cells.fold(0, (a, b) => a + b), expected, reason: 'total $total, semente $seed');
        expect(cells.every((c) => cardValues.contains(c ~/ 100) && c % 100 == 0), isTrue, reason: '$cells');
        expect([...cells]..sort(), cells);
        expect(cells.length, lessThanOrEqualTo(80)); // o servidor aceita até 80 casas
      }
    }
  });

  test('R\$ 500 dá umas 20 casas, misturando valores pequenos e grandes', () {
    final cells = makeCard(500, random: math.Random(7));
    expect(cells.length, inInclusiveRange(17, 25));
    expect(cells.where((c) => c <= 1500).length, greaterThanOrEqualTo(4));
    expect(cells.where((c) => c >= 3000).length, greaterThanOrEqualTo(4));
  });

  test('fora dos limites, o extra fica entre R\$ 100 e R\$ 1.500', () {
    expect(makeCard(10, random: math.Random(1)).fold(0, (a, b) => a + b), 10000);
    expect(makeCard(99999, random: math.Random(1)).fold(0, (a, b) => a + b), 150000);
  });

  test('casa livre do valor do aporte e sorteio só entre as livres', () {
    const card = SavingsCard(1, null, null, [500, 1000, 1000, 2500], {1: CardMark(9, 1, '')}, '');
    expect(freeCellFor(card, 1000), 2); // a primeira de R$ 10 já está riscada
    expect(freeCellFor(card, 4000), isNull);
    for (var seed = 0; seed < 20; seed++) {
      expect(drawCell(card, random: math.Random(seed)), isNot(1));
    }
    const full = SavingsCard(2, null, null, [500], {0: CardMark(9, 1, '')}, '');
    expect(drawCell(full), isNull);
    expect(full.complete, isTrue);
    expect(card.markedCents, 1000);
    expect(card.totalCents, 5000);
  });
}
