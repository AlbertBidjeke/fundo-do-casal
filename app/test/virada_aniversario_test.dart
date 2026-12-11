import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/month_turn.dart';

AppData _data(
  String today, {
  int reminderDay = 5,
  bool reminderOn = true,
  List<int> quick = const [50000],
  List<String> aportes = const [],
  Programado? prog,
}) {
  final me = Person(1, 'ele@teste', 'ele', null, reminderDay, reminderOn, quick);
  return AppData(
    me,
    [me],
    [
      for (final (i, date) in aportes.indexed) Movement(id: i + 1, personId: 1, date: date, type: MoveType.aporte, cents: 50000),
    ],
    const [],
    const [],
    const {},
    today,
    const {},
    const [],
    const {},
    const [],
    const [],
    const [],
    const {},
    const {},
    const [],
    null,
    [?prog],
  );
}

void main() {
  group('virada do mês: o próximo aporte', () {
    test('compra programada: o dia dela, e o do mês que vem quando a deste já entrou', () {
      final n = nextAporte(_data('2026-12-11', prog: const Programado(1, 80000, 15, '2026-06-01', '2026-11')));
      expect((n.date, n.amount, n.programado, n.doneThisMonth), ('2026-12-15', 800.0, true, false));
      final done = nextAporte(_data('2026-12-11', aportes: ['2026-12-05'], prog: const Programado(1, 80000, 5, '2026-06-01', '2026-12')));
      expect((done.date, done.doneThisMonth), ('2027-01-05', true));
    });

    test('lembrete: o deste mês (atrasado se já passou) e, depois do aporte, o do mês que vem', () {
      final n = nextAporte(_data('2026-12-11'), share: 750);
      expect((n.date, n.amount), ('2026-12-05', 750.0));
      expect(n.late('2026-12-11'), isTrue);
      final done = nextAporte(_data('2026-12-11', aportes: ['2026-12-03']));
      expect((done.date, done.doneThisMonth, done.late('2026-12-11')), ('2027-01-05', true, false));
      // 1º dia útil: em janeiro de 2027, o dia 1 é feriado (sexta) e o primeiro dia útil é a segunda, dia 4
      expect(nextAporte(_data('2026-12-11', reminderDay: 101, aportes: ['2026-12-01'])).date, '2027-01-04');
    });

    test('sem lembrete: sem dia; o valor vem do primeiro botão rápido, ou de nada', () {
      final n = nextAporte(_data('2026-12-11', reminderOn: false));
      expect((n.date, n.amount, n.late('2026-12-11')), (null, 500.0, false));
      expect(nextAporte(_data('2026-12-11', reminderOn: false, quick: const [])).amount, isNull);
    });
  });

  group('aniversário do fundo', () {
    test('na semana do primeiro aporte, a cada ano', () {
      int? at(String today) => fundAnniversary(_data(today, aportes: ['2026-06-03', '2026-05-11']));
      expect(at('2026-12-11'), isNull);
      expect(at('2027-05-10'), isNull);
      expect(at('2027-05-11'), 1);
      expect(at('2027-05-17'), 1);
      expect(at('2027-05-18'), isNull);
      expect(at('2028-05-12'), 2);
    });

    test('sem aporte não há aniversário; 29/02 comemora em 01/03 nos anos sem 29', () {
      expect(fundAnniversary(_data('2027-05-11')), isNull);
      expect(fundAnniversary(_data('2029-03-01', aportes: ['2028-02-29'])), 1);
      expect(fundAnniversary(_data('2029-02-28', aportes: ['2028-02-29'])), isNull);
    });
  });
}
