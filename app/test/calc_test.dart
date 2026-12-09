import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/model.dart';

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
  final selic = SelicIndex(selicFake());

  test('fator da Selic conta os dias úteis depois da aplicação', () {
    // 01/06 (seg) aplicado -> rende 02, 03, 04, 05/06 = 4 dias úteis até sexta 05/06
    expect(selic.factor('2026-06-01', '2026-06-05'), closeTo(math.pow(1.0005, 4), 1e-12));
    // fim de semana não rende
    expect(selic.factor('2026-06-05', '2026-06-07'), closeTo(1.0, 1e-12));
    expect(selic.factor('2026-06-05', '2026-06-05'), 1.0);
  });

  test('IR e IOF regressivos', () {
    expect(irRate(10), 0.225);
    expect(irRate(181), 0.20);
    expect(irRate(400), 0.175);
    expect(irRate(721), 0.15);
    expect(iofRate(1), 0.96);
    expect(iofRate(29), 0.03);
    expect(iofRate(30), 0.0);
  });

  test('fatias: quem entra depois compra fatias mais caras, e a divisão bate com o patrimônio', () {
    final p = Portfolio([
      mov(1, 1, '2026-06-01', MoveType.aporte, 100),
      mov(2, 2, '2026-07-01', MoveType.aporte, 100),
    ], selic, '2026-08-31');
    final f = p.fund();
    final gross = p.now().gross;
    expect(f.byPerson[1]!.shares, closeTo(100, 1e-9)); // primeira fatia a R$ 1,00
    expect(f.byPerson[2]!.shares, lessThan(100)); // fatia já valia mais de R$ 1,00
    expect(f.total, closeTo(gross, 1e-6));
    // ele aplicou antes: tem mais que ela
    expect(f.byPerson[1]!.value, greaterThan(f.byPerson[2]!.value));
    // com um único título, a parte de cada um é exatamente o valor dos seus aportes
    expect(f.byPerson[1]!.value, closeTo(p.now(personId: 1).gross, 1e-6));
    expect(f.byPerson[2]!.value, closeTo(p.now(personId: 2).gross, 1e-6));
  });

  test('saque consome os aportes mais antigos e devolve fatias', () {
    final p = Portfolio([
      mov(1, 1, '2026-06-01', MoveType.aporte, 100),
      mov(2, 1, '2026-06-15', MoveType.aporte, 100),
      mov(3, 1, '2026-07-01', MoveType.saque, 50),
    ], selic, '2026-07-01');
    final s = p.now(personId: 1);
    expect(s.invested, closeTo(150, 1e-9));
    final semSaque = Portfolio([
      mov(1, 1, '2026-06-01', MoveType.aporte, 100),
      mov(2, 1, '2026-06-15', MoveType.aporte, 100),
    ], selic, '2026-07-01').now(personId: 1);
    expect(s.gross, closeTo(semSaque.gross - 50, 1e-6));
    expect(p.fund().total, closeTo(s.gross, 1e-6));
  });

  test('valor líquido desconta IR e IOF', () {
    final p = Portfolio([mov(1, 1, '2026-06-01', MoveType.aporte, 1000)], selic, '2026-08-31');
    final s = p.now();
    final earn = s.gross - 1000;
    expect(earn, greaterThan(0));
    expect(s.tax, closeTo(earn * 0.225, 1e-6)); // 91 dias: 22,5%, sem IOF
    expect(s.net, closeTo(1000 + earn * 0.775, 1e-6));
  });

  test('evolução mensal tem um ponto por mês até hoje', () {
    final p = Portfolio([mov(1, 1, '2026-06-05', MoveType.aporte, 100)], selic, '2026-08-20');
    final m = p.monthly();
    expect(m.map((e) => e.date).toList(), ['2026-06-30', '2026-07-31', '2026-08-20']);
    expect(m.last.gross, greaterThan(m.first.gross));
  });

  test('meses seguidos com aporte', () {
    final p = Portfolio([
      mov(1, 1, '2026-06-05', MoveType.aporte, 100),
      mov(2, 1, '2026-07-05', MoveType.aporte, 100),
      mov(3, 2, '2026-07-06', MoveType.aporte, 100),
      mov(4, 1, '2026-08-05', MoveType.aporte, 100),
      mov(5, 2, '2026-08-06', MoveType.aporte, 100),
    ], selic, '2026-08-20');
    expect(p.streak(personId: 1), 3);
    expect(p.streak(personId: 2), 2);
    expect(p.streak(both: true, people: [1, 2]), 2);
  });

  test('aporte mensal para a meta', () {
    expect(monthlyContribution(0, 1200, 12, 0), closeTo(100, 1e-9));
    // com rendimento, precisa de menos
    expect(monthlyContribution(0, 1200, 12, 0.01), lessThan(100));
    // já chega só rendendo
    expect(monthlyContribution(2000, 1200, 12, 0.01), 0);
    expect(monthsUntil('2026-12-09', '2027-07'), 7);
  });

  test('simulador: aportar mais chega antes', () {
    final a = monthsToReach(0, 3000, 200, 0.01)!;
    final b = monthsToReach(0, 3000, 300, 0.01)!;
    expect(b, lessThan(a));
    expect(monthsToReach(0, 1e12, 1, 0.0), isNull);
  });

  test('status da meta', () {
    GoalProgress g(double cur) => goalProgress(
          current: cur, target: 1200, deadline: '2027-06', createdOn: '2026-06-01',
          valueAtCreation: 0, today: '2026-12-01', monthlyRate: 0);
    expect(g(700).status, GoalStatus.noRitmo); // planejado: 600
    expect(g(560).status, GoalStatus.umPoucoAtras);
    expect(g(300).status, GoalStatus.precisaReforcar);
    expect(g(1300).status, GoalStatus.concluida);
  });
}
