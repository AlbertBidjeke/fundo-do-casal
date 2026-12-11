import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/readjust.dart';
import 'package:fundo_casal/why_earned.dart';

// Dias úteis de junho a agosto de 2026 com Selic de 0,05% ao dia (para contas fáceis).
List<SelicDay> selicFake() {
  final out = <SelicDay>[];
  var d = DateTime.utc(2026, 6, 1);
  while (d.isBefore(DateTime.utc(2026, 9, 1))) {
    if (d.weekday <= 5) out.add(SelicDay(isoDate(d), 0.05));
    d = d.add(const Duration(days: 1));
  }
  return out;
}

Movement mov(int id, int person, String date, MoveType t, double reais) =>
    Movement(id: id, personId: person, date: date, type: t, cents: (reais * 100).round());

void main() {
  group('reajuste do combinado', () {
    // R$ 100 por mês desde maio de 2026, com um extra de R$ 30 em agosto; antes disso, R$ 150
    final moves = [
      mov(1, 1, '2026-03-05', MoveType.aporte, 150),
      mov(2, 1, '2026-04-05', MoveType.aporte, 150),
      for (var m = 5; m <= 12; m++) mov(10 + m, 1, '2026-${m.toString().padLeft(2, '0')}-05', MoveType.aporte, 100),
      mov(40, 1, '2026-08-20', MoveType.aporte, 30),
      mov(41, 2, '2026-01-05', MoveType.aporte, 100), // da outra pessoa: não conta
    ];
    final ipca = {for (var m = 1; m <= 12; m++) '2026-${m.toString().padLeft(2, '0')}': 0.5};

    test('o valor vale desde o primeiro mês da sequência; extra de outro valor não quebra', () {
      expect(valueSince(moves, 1, 10000, '2026-12'), '2026-05');
      expect(valueSince(moves, 1, 15000, '2026-12'), '2026-03'); // a sequência mais recente de R$ 150
      expect(valueSince(moves, 1, 99900, '2026-12'), isNull);
    });

    test('em janeiro: inflação só dos meses depois que o valor começou, arredondada para cima em reais', () {
      final r = readjustFor(today: '2027-01-15', ipca: ipca, moves: moves, personId: 1, cents: 10000)!;
      expect(r.year, 2026);
      expect(r.from, '2026-06');
      expect(r.partialYear, isTrue);
      expect(r.inflation, closeTo(math.pow(1.005, 7) - 1, 1e-12)); // junho a dezembro
      expect(r.toCents, 10400); // 100 × 1,0355 = 103,55 → R$ 104
    });

    test('4% no ano: R\$ 100 viram R\$ 104 (sem virar 105 pela conta com fração)', () {
      final old = [for (var m = 1; m <= 12; m++) mov(m, 1, '2026-${m.toString().padLeft(2, '0')}-05', MoveType.aporte, 100), mov(99, 1, '2025-12-05', MoveType.aporte, 100)];
      final flat = {for (var m = 1; m <= 12; m++) '2026-${m.toString().padLeft(2, '0')}': m == 1 ? 4.0 : 0.0};
      final r = readjustFor(today: '2027-02-10', ipca: flat, moves: old, personId: 1, cents: 10000)!;
      expect(r.from, '2026-01'); // começou antes: conta o ano inteiro, não mais
      expect(r.partialYear, isFalse);
      expect(r.toCents, 10400);
    });

    test('fora de janeiro e fevereiro, sem o IPCA de dezembro ou começando em dezembro: nada a sugerir', () {
      expect(readjustFor(today: '2026-12-10', ipca: ipca, moves: moves, personId: 1, cents: 10000), isNull);
      expect(readjustFor(today: '2027-03-01', ipca: ipca, moves: moves, personId: 1, cents: 10000), isNull);
      expect(readjustFor(today: '2027-01-15', ipca: {...ipca}..remove('2026-12'), moves: moves, personId: 1, cents: 10000), isNull);
      final dec = [mov(1, 1, '2026-12-05', MoveType.aporte, 200)];
      expect(readjustFor(today: '2027-01-15', ipca: ipca, moves: dec, personId: 1, cents: 20000), isNull);
    });
  });

  test('por que rendeu: o que já estava rende o mês todo, cada aporte só depois que entra, e a soma bate com o fundo', () {
    final selic = SelicIndex(selicFake());
    final moves = [
      mov(1, 1, '2026-06-01', MoveType.aporte, 1000),
      mov(2, 2, '2026-07-10', MoveType.aporte, 100), // sexta
      mov(3, 1, '2026-07-20', MoveType.saque, 50), // segunda
      mov(4, 2, '2026-07-21', MoveType.pulo, 0),
    ];
    final p = Portfolio(moves, selic, '2026-08-31');
    final start = p.snapshot('2026-06-30').gross, end = p.snapshot('2026-07-31').gross;
    final total = (end - start) - (100 - 50);
    final w = whyEarned(selic: selic, moves: moves, startDate: '2026-06-30', endDate: '2026-07-31', startValue: start, total: total);
    expect(w.businessDays, 23); // julho de 2026: 23 dias de semana
    expect(w.dailyRate, closeTo(0.0005, 1e-12));
    expect(w.parts.length, 3); // saldo do começo, o aporte e o saque (o "não deu" fica de fora)
    expect(w.parts[0].date, isNull);
    expect(w.parts[0].earned, closeTo(start * (math.pow(1.0005, 23) - 1), 1e-9));
    expect(w.parts[1].days, 15); // depois de sexta 10/07: 13 a 31
    expect(w.parts[2].days, 9);
    expect(w.parts[2].earned, lessThan(0));
    expect(w.other.abs(), lessThan(1e-6)); // a conta explica o rendimento inteiro
    expect(w.yearlyRate, closeTo(math.pow(1.0005, 252) - 1, 1e-9));
    // base do imposto: só o rendimento do que continua no fundo. Antes do saque é tudo; depois, o que saiu já não conta
    expect(p.snapshot('2026-06-30').unrealized, closeTo(p.snapshot('2026-06-30').earnings, 1e-9));
    expect(p.snapshot('2026-07-31').unrealized, lessThan(p.snapshot('2026-07-31').earnings));
    expect(p.snapshot('2026-07-31').unrealized, greaterThan(0));
  });
}
