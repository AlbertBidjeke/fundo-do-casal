import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/budget.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/screens/goal_timeline.dart';
import 'package:fundo_casal/screens/plan_b.dart';
import 'package:fundo_casal/state.dart';

const _me = Person(1, 'ele@teste', 'ele', null, 5, true, []);

/// Selic zerada em todos os dias úteis de 2026 e 2027: o fundo é a soma dos aportes.
List<SelicDay> _selic() => [
  for (var d = DateTime.utc(2026); d.year < 2028; d = d.add(const Duration(days: 1)))
    if (d.weekday <= 5) SelicDay(isoDate(d), 0),
];

/// R$ 1.000 por mês em outubro, novembro e dezembro: R$ 3.000 no fundo e ritmo de R$ 1.000 por mês.
AppState _state(List<Goal> goals) {
  final moves = [
    for (final (i, date) in ['2026-10-05', '2026-11-05', '2026-12-05'].indexed)
      Movement(id: i + 1, personId: 1, date: date, type: MoveType.aporte, cents: 100000),
  ];
  final d = AppData(_me, const [_me], moves, goals, _selic(), const {}, '2026-12-11');
  final s = AppState()..data = d;
  s.selic = SelicIndex(d.selic);
  s.portfolio = Portfolio(d.movements, s.selic!, d.today);
  return s;
}

Goal _goal(int id, String name, int reais, String? deadline) => Goal(id, 'casal', name, 'flight', reais * 100, deadline, false, '2026-10-01 12:00:00');

void main() {
  test('plano B: quanto a mais por mês, quando chega no ritmo de agora e quanto teria no prazo', () {
    final viagem = _goal(1, 'Viagem', 10000, '2027-06');
    final s = _state([viagem]);
    final b = planBFor(s, viagem);
    expect(b.monthsLeft, 6);
    expect(b.projected, closeTo(9000, 0.01)); // 3.000 + 6 × 1.000
    expect(b.shortfall, closeTo(1000, 0.01));
    expect(b.extra, closeTo(7000 / 6 - 1000, 0.01)); // os 7.000 que faltam em 6 meses
    expect(b.arrives, 7); // no ritmo de agora: julho de 2027
  });

  test('plano B: meta que chega no ritmo de agora não pede nada a mais', () {
    final viagem = _goal(1, 'Viagem', 8000, '2027-06');
    final b = planBFor(_state([viagem]), viagem);
    expect(b.extra, 0);
    expect(b.shortfall, 0);
  });

  test('baratear a viagem: noites a menos ou hospedagem mais barata, com a folga junto', () {
    // 7 noites, 2 pessoas: 3.500 de hospedagem + 8 dias × 2 × 150 = 5.900, com 10% de folga = 6.490
    const b = TripBudget(nights: 7, people: 2, lodging: 500, food: 100, tours: 50, margin: 10);
    final cuts = budgetCuts(b, 1000);
    expect(cuts.nights, 2); // cada noite a menos tira 880 (com a folga)
    expect(b.total(1) - b.copyWith(nights: 7 - cuts.nights).total(1), greaterThanOrEqualTo(1000));
    expect(cuts.lodging, 370.12);
    expect(b.total(1) - b.copyWith(lodging: cuts.lodging).total(1), greaterThanOrEqualTo(1000));
    // faltando mais do que a viagem toda de hospedagem: só com hospedagem não dá, e noites só até sobrar uma
    expect(budgetCuts(b, 5000).lodging, isNull);
    expect(budgetCuts(b, 7000).nights, 0);
  });

  test('linha do tempo: as prontas primeiro, depois na ordem em que chegam; a sem prazo enche depois das com prazo', () {
    final s = _state([
      _goal(1, 'Um dia', 2000, null),
      _goal(2, 'Carro', 3000, '2028-01'),
      _goal(3, 'Viagem', 5000, '2027-06'),
      _goal(4, 'Presente', 1000, '2026-12'),
    ]);
    final stops = timelineStops(s);
    // fundo de 3.000 + 1.000 por mês, por ordem de prazo: presente (já), viagem (6.000), carro (9.000), um dia (11.000)
    expect([for (final x in stops) x.goal.name], ['Presente', 'Viagem', 'Carro', 'Um dia']);
    expect([for (final x in stops) x.months], [0, 3, 6, 8]);
    expect(stops.first.done, isTrue);
  });

  test('linha do tempo: a que não chega em 50 anos fica por último', () {
    final stops = timelineStops(_state([_goal(1, 'Casa', 1000000, '2035-12'), _goal(2, 'Viagem', 5000, '2027-06')]));
    expect([for (final x in stops) x.goal.name], ['Viagem', 'Casa']);
    expect(stops.last.months, isNull);
  });
}
