import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/budget.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/home_widget.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/state.dart';

const _me = Person(1, 'ele@teste', 'ele', null, 5, true, []);
const _ela = Person(2, 'ela@teste', 'ela', null, 5, true, []);

/// R$ 2.500 no fundo (Selic zerada).
AppState _state(List<Goal> goals, {String today = '2026-12-11'}) {
  final d = AppData(
    _me,
    const [_me, _ela],
    [Movement(id: 1, personId: 1, date: '2026-10-05', type: MoveType.aporte, cents: 250000)],
    goals,
    [for (var x = DateTime.utc(2026); x.year < 2028; x = x.add(const Duration(days: 1))) if (x.weekday <= 5) SelicDay(isoDate(x), 0)],
    const {},
    today,
  );
  final s = AppState()..data = d;
  s.selic = SelicIndex(d.selic);
  s.portfolio = Portfolio(d.movements, s.selic!, d.today);
  return s;
}

Goal _goal(int id, String name, int reais, String? deadline, {String owner = 'casal', String? tripDate, TripBudget? budget}) =>
    Goal(id, owner, name, 'flight', reais * 100, deadline, false, '2026-10-01 12:00:00', 'BRL', budget, tripDate);

void main() {
  test('a viagem mais perto com data marcada: nome, data da ida e % guardada, sem valores', () {
    final data = homeWidgetData(_state([
      _goal(1, 'Carro', 50000, '2027-03'),
      _goal(2, 'Viagem Chile', 10000, '2027-07', tripDate: '2027-07-10', budget: const TripBudget()),
    ]));
    expect(data, {'nome': 'Viagem Chile', 'viagem': true, 'data': '2027-07-10', 'pct': 0});
    expect(data.values.whereType<num>().every((v) => v <= 100), isTrue); // só a %, nada de reais
  });

  test('viagem sem data marcada mostra o mês do prazo; a que já acabou fica de fora', () {
    final data = homeWidgetData(_state([
      _goal(1, 'Praia', 2000, '2026-11', tripDate: '2026-11-20', budget: const TripBudget(nights: 5)), // já voltaram
      _goal(2, 'Serra', 2000, '2027-02', budget: const TripBudget()),
    ]));
    // a praia (prazo mais perto) ainda fica com a parte dela do fundo: 2.000; a serra, com os 500 que sobram
    expect(data, {'nome': 'Serra', 'viagem': true, 'quando': 'fev/2027', 'pct': 25});
  });

  test('sem viagem: a meta do casal de prazo mais perto que ainda falta; a meta pessoal da outra pessoa não conta', () {
    final data = homeWidgetData(_state([
      _goal(1, 'Viagem dela', 1000, '2027-01', owner: '2', tripDate: '2027-01-20', budget: const TripBudget()),
      _goal(2, 'Sofá', 1000, '2027-02'), // já completa com o fundo
      _goal(3, 'Carro', 20000, '2027-06'),
    ]));
    // o fundo enche primeiro o sofá (prazo mais perto): 1.500 sobram para o carro
    expect(data, {'nome': 'Carro', 'viagem': false, 'quando': 'jun/2027', 'pct': 7});
  });

  test('sem meta nenhuma: o widget convida a abrir o app', () {
    expect(homeWidgetData(_state(const [])), isEmpty);
  });
}
