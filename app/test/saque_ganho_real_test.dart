import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/inflation.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/state.dart';

const _me = Person(1, 'ele@teste', 'ele', null, 5, true, []);

/// Selic de todos os dias úteis de 2026 e 2027, [rate] % ao dia.
List<SelicDay> _selic(double rate) => [
  for (var d = DateTime.utc(2026); d.year < 2028; d = d.add(const Duration(days: 1)))
    if (d.weekday <= 5) SelicDay(isoDate(d), rate),
];

Movement _aporte(int id, String date, double reais) => Movement(id: id, personId: 1, date: date, type: MoveType.aporte, cents: (reais * 100).round());

AppState _state(List<Movement> moves, List<Goal> goals, {double selic = 0, Map<String, double> ipca = const {}}) {
  final d = AppData(_me, const [_me], moves, goals, _selic(selic), const {}, '2026-12-11', const {}, const [], const {}, const [], const [], const [], ipca);
  final s = AppState()..data = d;
  s.selic = SelicIndex(d.selic);
  s.portfolio = Portfolio(d.movements, s.selic!, d.today);
  return s;
}

Goal _goal(int id, String name, int reais, String deadline) => Goal(id, 'casal', name, 'flight', reais * 100, deadline, false, '2026-10-01 12:00:00');

void main() {
  group('imposto de um saque', () {
    // um aporte de janeiro (340 dias: 20% de IR) e um de 20 dias atrás (ainda com IOF)
    final s = _state([_aporte(1, '2026-01-05', 1000), _aporte(2, '2026-11-21', 1000)], const [], selic: 0.04);
    final p = s.portfolio!;
    final valueA = 1000 * s.selic!.factor('2026-01-05', '2026-12-11');

    test('sacando tudo, o imposto é o mesmo do "se sacar hoje"', () {
      final now = p.now(personId: 1);
      expect(p.withdrawTax(now.gross, personId: 1), closeTo(now.tax, 1e-6));
      // mais do que tem: conta só o que tem
      expect(p.withdrawTax(now.gross * 3, personId: 1), closeTo(now.tax, 1e-6));
    });

    test('sai das parcelas mais antigas primeiro: o aporte de janeiro, com 20% de IR e sem IOF', () {
      expect(p.withdrawTax(valueA, personId: 1), closeTo((valueA - 1000) * 0.20, 1e-6));
      expect(p.withdrawTax(valueA / 2, personId: 1), closeTo((valueA - 1000) * 0.10, 1e-6));
    });
  });

  group('e se a gente tirar?', () {
    // R$ 1.000 por mês em out, nov e dez: R$ 3.000 no fundo e ritmo de R$ 1.000; Selic zerada (sem imposto)
    final moves = [_aporte(1, '2026-10-05', 1000), _aporte(2, '2026-11-05', 1000), _aporte(3, '2026-12-05', 1000)];
    final goals = [_goal(1, 'Viagem', 5000, '2027-06'), _goal(2, 'Presente', 1000, '2026-12')];

    test('a viagem atrasa; o presente, que já está completo, continua', () {
      final w = _state(moves, goals).withdrawPreview(1500, 1);
      expect(w.gross, 1500);
      expect(w.tax, 0);
      expect(w.net, 1500);
      expect(w.available, closeTo(3000, 1e-9));
      // viagem: com 2.000 hoje chega em 3 meses; com 500, em 5
      expect(w.delays, {1: (3, 5)});
    });

    test('tirando mais, o presente deixa de estar completo', () {
      final w = _state(moves, goals).withdrawPreview(2500, 1);
      expect(w.delays, {1: (3, 6), 2: (0, 1)});
    });

    test('mais do que tem no fundo: a conta usa o que tem', () {
      final w = _state(moves, goals).withdrawPreview(5000, 1);
      expect(w.gross, closeTo(3000, 1e-9));
      expect(w.available, closeTo(3000, 1e-9));
    });
  });

  group('ganho real depois do imposto', () {
    test('o imposto sai do rendimento antes de comparar com a inflação', () {
      const r = InflationYear(2026, '2026-01', '2026-11', 0.04, 0.12, 100, 0.2, 500);
      expect(r.real, closeTo(1.12 / 1.04 - 1, 1e-12));
      expect(r.realAfterTax, closeTo(1.096 / 1.04 - 1, 1e-12));
      expect(r.moneyAfterTax, closeTo(0, 1e-9));
    });

    test('no fundo: a parte do imposto é a dos aportes de vocês no fim do período', () {
      final ipca = {for (var m = 1; m <= 11; m++) '2026-${m.toString().padLeft(2, '0')}': 0.4};
      final s = _state([_aporte(1, '2026-01-05', 1000)], const [], selic: 0.04, ipca: ipca);
      final r = inflationYear(s.data!, s.selic!, s.portfolio)!;
      expect(r.to, '2026-11');
      // um aporte de 5 de janeiro: em 30 de novembro tem 329 dias, 20% de IR
      expect(r.taxRate, closeTo(0.20, 1e-9));
      final end = s.portfolio!.snapshot('2026-11-30').gross;
      expect(r.earned, closeTo(end - 1000, 1e-6));
      expect(r.moneyAfterTax, closeTo(r.money! - (end - 1000) * 0.20, 1e-6));
      expect(r.realAfterTax, lessThan(r.real));
    });

    test('sem dinheiro no fundo: o IR pelo tempo do período', () {
      final ipca = {for (var m = 1; m <= 11; m++) '2026-${m.toString().padLeft(2, '0')}': 0.4};
      final s = _state(const [], const [], selic: 0.04, ipca: ipca);
      final r = inflationYear(s.data!, s.selic!, s.portfolio)!;
      expect(r.money, isNull);
      expect(r.taxRate, 0.20); // 31/12/2025 a 30/11/2026: 334 dias
    });
  });
}
