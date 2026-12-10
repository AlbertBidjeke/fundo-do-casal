import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/investments.dart';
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

Investment inv(int id, String kind, {int person = 1, double? rate, bool taxFree = false, String? currency, int? goal}) =>
    Investment(id, person, 'Teste $id', kind, rate, taxFree, currency, null, goal, '2026-06-01 00:00:00');

InvMove mv(int id, int invId, String date, String type, double reais, [double? qty]) => InvMove(id, invId, date, type, (reais * 100).round(), qty);

void main() {
  final days = selicFake();
  final selic = SelicIndex(days);
  const today = '2026-08-31';
  Investments make(List<Investment> list, List<InvMove> moves, {Map<String, double> rates = const {}}) =>
      Investments(list, moves, days, selic, today, (c) => rates[c]);

  test('CDI fica 0,1 ponto ao ano abaixo da Selic', () {
    expect(annualFromDaily(cdiDaily(0.05)), closeTo(annualFromDaily(0.05) - 0.001, 1e-9));
  });

  test('Tesouro Selic rende a Selic dos dias úteis', () {
    final i = inv(1, 'selic');
    final x = make([i], [mv(1, 1, '2026-06-01', 'aplicacao', 1000)]);
    // aplicado na segunda 01/06: rende 02, 03, 04 e 05/06
    expect(x.valueAt(i, '2026-06-05').gross, closeTo(1000 * math.pow(1.0005, 4), 1e-6));
    expect(x.valueAt(i, '2026-06-05').tax, greaterThan(0));
    expect(x.valueAt(i, '2026-05-31').gross, 0);
  });

  test('110% do CDI e isento de IR', () {
    final i = inv(1, 'cdi', rate: 110, taxFree: true);
    final x = make([i], [mv(1, 1, '2026-06-01', 'aplicacao', 1000)]);
    final daily = cdiDaily(0.05) * 1.1;
    final v = x.valueAt(i, '2026-06-05');
    expect(v.gross, closeTo(1000 * math.pow(1 + daily / 100, 4), 1e-6));
    expect(v.tax, 0);
  });

  test('prefixado segue a taxa fixa nos dias úteis', () {
    final i = inv(1, 'pre', rate: 12.5);
    final x = make([i], [mv(1, 1, '2026-06-01', 'aplicacao', 1000)]);
    expect(x.valueAt(i, '2026-06-05').gross, closeTo(1000 * math.pow(1.125, 4 / 252), 1e-6));
  });

  test('moeda guardada vale a quantidade × a cotação de hoje', () {
    final i = inv(1, 'moeda', currency: 'USD');
    final moves = [
      mv(1, 1, '2026-06-10', 'aplicacao', 2750, 500),
      mv(2, 1, '2026-07-10', 'aplicacao', 1100, 200),
      mv(3, 1, '2026-08-10', 'resgate', 600, 100),
    ];
    final x = make([i], moves, rates: {'USD': 5.5});
    expect(x.quantityAt(i, '2026-07-31'), 700);
    expect(x.valueAt(i, '2026-07-31').gross, closeTo(3850, 1e-9));
    final now = x.now(i);
    expect(now.gross, closeTo(3300, 1e-9));
    expect(now.invested, closeTo(3250, 1e-9));
    expect(now.tax, 0);
    // sem cotação: mostra quanto custou
    expect(make([i], moves).now(i).gross, closeTo(3250, 1e-9));
  });

  test('"outro" vale o último valor informado, mais o que entrou e menos o que saiu depois', () {
    final i = inv(1, 'manual');
    final x = make([i], [
      mv(1, 1, '2026-06-01', 'aplicacao', 1000),
      mv(2, 1, '2026-06-30', 'valor', 1200),
      mv(3, 1, '2026-07-10', 'aplicacao', 100),
      mv(4, 1, '2026-07-20', 'resgate', 50),
    ]);
    expect(x.valueAt(i, '2026-06-15').gross, 1000);
    final v = x.valueAt(i, '2026-07-31');
    expect(v.gross, closeTo(1250, 1e-9));
    expect(v.invested, closeTo(1050, 1e-9));
    expect(v.earnings, closeTo(200, 1e-9));
    expect(x.lastValue(i)?.amount, 1200);
    expect(x.monthly(i).map((s) => s.date), ['2026-06-30', '2026-07-31', '2026-08-31']);
  });

  test('somas por pessoa, por meta e o fluxo do período', () {
    final a = inv(1, 'manual', person: 1, goal: 9), b = inv(2, 'manual', person: 2);
    final x = make([a, b], [
      mv(1, 1, '2026-06-01', 'aplicacao', 1000),
      mv(2, 2, '2026-06-01', 'aplicacao', 500),
      mv(3, 1, '2026-07-10', 'aplicacao', 100),
      mv(4, 2, '2026-07-20', 'resgate', 50),
      mv(5, 1, '2026-07-25', 'valor', 2000),
    ]);
    expect(x.totalAt(today).gross, closeTo(2450, 1e-9));
    expect(x.totalAt(today, personId: 1).gross, closeTo(2000, 1e-9));
    expect(x.totalAt(today, goalId: 9).gross, closeTo(2000, 1e-9));
    expect(x.totalAt(today, personId: 2).gross, closeTo(450, 1e-9));
    expect(x.netFlow('2026-06-30', '2026-07-31'), closeTo(50, 1e-9)); // +100 − 50; o valor informado não é fluxo
    expect(x.netFlow('2026-06-30', '2026-07-31', personId: 1), closeTo(100, 1e-9));
    expect(x.of(2).map((i) => i.id), [2]);
  });
}
