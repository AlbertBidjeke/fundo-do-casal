import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/budget.dart';
import 'package:fundo_casal/pieces.dart';

void main() {
  test('o dinheiro guardado pinta os pedaços em ordem e o próximo pedaço diz quanto falta', () {
    // fim de semana em reais: 3 noites de R$ 150, comida R$ 60 e passeios R$ 30 por pessoa por dia
    const b = TripBudget(nights: 3, people: 2, lodging: 150, food: 60, tours: 30, flightsBrl: 0, margin: 10);
    final p = tripPieces(b, 1, pool: 707);
    // sem passagens no orçamento, o grupo não aparece
    expect([for (final g in p.groups) g.kind], [PieceKind.lodging, PieceKind.food, PieceKind.tours, PieceKind.margin]);
    final lodging = p.groups[0], food = p.groups[1], tours = p.groups[2];
    expect(lodging.full, isTrue);
    expect(lodging.bought, isFalse);
    expect(lodging.countText, '3 de 3 noites');
    // sobram R$ 257 para 12 refeições de R$ 40: 6 inteiras e a 7ª com 42,5%
    expect(food.units, 12);
    expect(food.countText, '6 de 12 refeições');
    expect(food.fills()[5], 1);
    expect(food.fills()[6], closeTo(0.425, 1e-9));
    expect(food.fills()[7], 0);
    expect(tours.covered, 0);
    final next = p.next!;
    expect(next.group.kind, PieceKind.food);
    expect(next.group.nth(next.n), 'a 7ª refeição para os dois');
    expect(next.missing, closeTo(23, 1e-9));
    expect(p.complete, isFalse);
  });

  test('compras pintam o próprio grupo e a moeda trocada conta como dinheiro guardado', () {
    // a viagem ao Chile dos dados de teste: passagens e hotel comprados, pesos já trocados
    const b = TripBudget(nights: 7, people: 2, lodging: 300000 / 7, food: 25000, tours: 20000, flightsBrl: 3600, margin: 10);
    const rate = 0.0055;
    final p = tripPieces(b, rate, paid: {PieceKind.flights: 3600 / rate, PieceKind.lodging: 300000}, pool: 150000 + 600000);
    final flights = p.groups[0], lodging = p.groups[1], food = p.groups[2], tours = p.groups[3], margin = p.groups[4];
    expect(flights.units, 2);
    expect(flights.bought, isTrue);
    expect(lodging.bought, isTrue);
    expect(lodging.whole, 7); // 300.000 / (300.000 / 7) não pode virar 6
    expect(food.countText, '24 de 24 refeições');
    expect(tours.full, isTrue);
    // sobram CLP 30.000 para a folga de 10%
    expect(margin.units, 1);
    expect(margin.countText, '17%');
    expect(p.next!.group.nth(p.next!.n), 'a folga para imprevistos');
    expect(p.next!.missing, closeTo(b.marginTotal(rate) - 30000, 1e-6));
  });

  test('compra acima do previsto não pinta outros grupos; "outro" vai para a folga', () {
    const b = TripBudget(nights: 2, people: 2, lodging: 100, food: 0, tours: 0, flightsBrl: 0, margin: 10);
    final p = tripPieces(b, 1, paid: {PieceKind.lodging: 260, PieceKind.margin: 5});
    expect([for (final g in p.groups) g.kind], [PieceKind.lodging, PieceKind.margin]);
    expect(p.groups[0].covered, 200);
    expect(p.groups[0].bought, isTrue);
    expect(p.groups[1].countText, '25%');
    expect(p.next!.missing, closeTo(15, 1e-9));
  });

  test('viagem longa: comida por dia e ícones que valem mais de uma noite', () {
    const b = TripBudget(nights: 40, people: 2, lodging: 100, food: 50, tours: 10, flightsBrl: 0, margin: 0);
    final p = tripPieces(b, 1, pool: 300);
    final lodging = p.groups[0], food = p.groups[1];
    expect(lodging.perIcon, 2);
    expect(lodging.icons, 20);
    expect(lodging.fills().take(3).toList(), [1, 0.5, 0]); // 3 noites: o 2º ícone (noites 3 e 4) pela metade
    expect(food.units, 41);
    expect(food.count, 'dias');
    expect(food.nth(1), 'o 1º dia de comida para os dois');
    expect(p.groups.any((g) => g.kind == PieceKind.margin), isFalse); // sem folga no orçamento
  });

  test('uma pessoa só: passagem única em % e frases sem "para os dois"', () {
    const b = TripBudget(nights: 1, people: 1, lodging: 100, food: 30, tours: 0, flightsBrl: 500, margin: 0);
    final p = tripPieces(b, 1, pool: 250);
    expect(p.groups[0].countText, '50%');
    expect(p.next!.group.nth(p.next!.n), 'a passagem');
    expect(p.next!.missing, closeTo(250, 1e-9));
    expect(p.groups[2].nth(1), 'a 1ª refeição');
  });

  test('com o valor da meta, a folga fecha a conta: o último pedaço falta o mesmo que a meta', () {
    // orçamento de R$ 1.287 (subtotal 1.170 + 10%), mas a meta foi salva em R$ 1.300
    const b = TripBudget(nights: 3, people: 2, lodging: 150, food: 60, tours: 30, flightsBrl: 0, margin: 10);
    final p = tripPieces(b, 1, pool: 1250, target: 1300);
    final margin = p.groups.last;
    expect(margin.kind, PieceKind.margin);
    expect(margin.planned, closeTo(130, 1e-9));
    expect(p.next!.missing, closeTo(1300 - 1250, 1e-9));
    // sem folga no orçamento, a sobra de centavos da cotação não vira grupo
    const semFolga = TripBudget(nights: 3, people: 2, lodging: 150, food: 60, tours: 30, flightsBrl: 0, margin: 0);
    expect(tripPieces(semFolga, 1, target: 1172).groups.any((g) => g.kind == PieceKind.margin), isFalse);
    expect(tripPieces(semFolga, 1, target: 1300).groups.last.planned, closeTo(130, 1e-9));
  });

  test('com dinheiro para tudo, a viagem fica completa e não há próximo pedaço', () {
    const b = TripBudget(nights: 3, people: 2, lodging: 150, food: 60, tours: 30, flightsBrl: 900, margin: 10);
    final p = tripPieces(b, 1, pool: 1e9);
    expect(p.complete, isTrue);
    expect(p.next, isNull);
    expect(p.groups.every((g) => g.fills().every((f) => f == 1)), isTrue);
  });
}
