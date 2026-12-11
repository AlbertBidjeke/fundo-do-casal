import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/investments.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/screens/all_together.dart';
import 'package:fundo_casal/state.dart';

const _ele = Person(1, 'ele@teste', 'ele', null, 5, true, []);
const _ela = Person(2, 'ela@teste', 'ela', null, 5, true, []);

/// Selic zerada em 2026: cada coisa vale o que entrou.
List<SelicDay> _selic() => [
  for (var d = DateTime.utc(2026); d.year < 2027; d = d.add(const Duration(days: 1)))
    if (d.weekday <= 5) SelicDay(isoDate(d), 0),
];

AppState _state(List<InvMove> invMoves) {
  final moves = [
    Movement(id: 1, personId: 1, date: '2026-10-05', type: MoveType.aporte, cents: 100000),
    Movement(id: 2, personId: 1, date: '2026-12-05', type: MoveType.aporte, cents: 100000),
  ];
  const investments = [Investment(1, 1, 'CDB', 'selic', null, false, null, null, null, '2026-09-01 00:00:00')];
  final d = AppData(_ele, const [_ele, _ela], moves, const [], _selic(), const {}, '2026-12-11', const {}, const [], const {}, const [], investments, invMoves);
  final s = AppState()..data = d;
  s.selic = SelicIndex(d.selic);
  s.portfolio = Portfolio(d.movements, s.selic!, d.today);
  s.investments = Investments(d.investments, d.invMoves, d.selic, s.selic!, d.today, s.rate);
  return s;
}

void main() {
  test('um ponto no fim de cada mês, e o mês de hoje termina hoje', () {
    expect(monthEnds('2026-10-15', '2026-12-11'), ['2026-10-31', '2026-11-30', '2026-12-11']);
    expect(monthEnds('2026-12-01', '2026-12-11'), ['2026-12-11']);
    // virada de ano e fevereiro de ano bissexto
    expect(monthEnds('2027-12-20', '2028-03-01'), ['2027-12-31', '2028-01-31', '2028-02-29', '2028-03-01']);
    // hoje no último dia do mês: um ponto só
    expect(monthEnds('2026-11-05', '2026-11-30'), ['2026-11-30']);
  });

  test('tudo junto: o fundo e os outros investimentos somados ponto a ponto', () {
    final a = allTogether(_state([const InvMove(1, 1, '2026-11-10', 'aplicacao', 50000)]))!;
    expect([for (final p in a.total) p.date], ['2026-10-31', '2026-11-30', '2026-12-11']);
    expect([for (final p in a.fund) p.gross], [1000, 1000, 2000]);
    expect([for (final p in a.others) p.gross], [0, 500, 500]);
    expect([for (final p in a.total) p.gross], [1000, 1500, 2500]);
  });

  test('começa no que veio primeiro: um investimento antes do primeiro aporte no fundo', () {
    final a = allTogether(_state([const InvMove(1, 1, '2026-09-20', 'aplicacao', 50000)]))!;
    expect(a.total.first.date, '2026-09-30');
    expect(a.total.first.gross, 500);
  });

  test('nada antes de 2026, quando os dados do app começam: o que já existia é o ponto de partida', () {
    final a = allTogether(_state([const InvMove(1, 1, '2025-06-10', 'aplicacao', 50000)]))!;
    expect(a.total.first.date, '2026-01-31');
    expect(a.others.first.gross, 500);
  });

  test('sem outros investimentos (de vocês ou da pessoa), não há gráfico novo', () {
    final s = _state([const InvMove(1, 1, '2026-11-10', 'aplicacao', 50000)]);
    expect(allTogether(s, personId: 2), isNull);
    expect(allTogether(s, personId: 1), isNotNull);
  });
}
