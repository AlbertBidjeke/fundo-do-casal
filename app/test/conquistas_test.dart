import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/conquistas.dart';
import 'package:fundo_casal/model.dart';

const ele = Person(1, 'ele@teste', 'ele', null, 5, true, [50000]);
const ela = Person(2, 'ela@teste', 'ela', null, 5, true, [50000]);

Movement aporte(int id, int person, String date, int cents) => Movement(id: id, personId: person, date: date, type: MoveType.aporte, cents: cents);

AppData dados(String today, {List<Movement> moves = const [], List<Challenge> challenges = const [], List<SavingsCard> cards = const []}) => AppData(
      ele,
      const [ele, ela],
      moves,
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
      challenges,
      null,
      const [],
      cards,
    );

Challenge desafio(int id, String month, String status, {int? saved, String title = 'Café feito em casa'}) =>
    Challenge(id, month, title, status, null, saved, null, 1, null);

SavingsCard semanas(String createdAt, Iterable<int> saved, {int base = 100}) => SavingsCard(
      9,
      null,
      1,
      weekCells(base),
      {for (final k in saved) k: CardMark(100 + k, 1, createdAt)},
      createdAt,
      kind: 'semanas',
    );

void main() {
  group('desafio das 52 semanas', () {
    test('a semana k vale k vezes a primeira e o total é 1.378 vezes', () {
      final c = weekCells(200);
      expect((c.length, c.first, c[2], c.last, c.fold(0, (a, b) => a + b)), (52, 200, 600, 10400, 1378 * 200));
    });

    test('a semana do desafio conta do dia em que começou, sem passar de 52', () {
      final c = semanas('2026-12-01 10:00:00', const []);
      expect(currentWeek(c, '2026-12-01'), 1);
      expect(currentWeek(c, '2026-12-07'), 1);
      expect(currentWeek(c, '2026-12-08'), 2);
      expect(currentWeek(c, '2028-06-01'), 52);
      expect(daysToNextWeek(c, '2026-12-07'), 1);
      expect(daysToNextWeek(c, '2026-12-08'), 7);
    });

    test('semanas atrasadas: as que já chegaram e não foram guardadas', () {
      expect(weeksBehind(semanas('2026-12-01', const [0]), '2026-12-16'), 2); // semana 3, só a 1 guardada
      expect(weeksBehind(semanas('2026-12-01', const [0, 1, 2]), '2026-12-16'), 0);
    });

    test('o desafio das 52 semanas não é a cartela da viagem', () {
      final cartela = SavingsCard(1, null, 1, const [500, 1000], const {}, '2026-11-01');
      final d = dados('2026-12-13', cards: [cartela, semanas('2026-12-01', const [])]);
      expect(weeksCard(d)?.id, 9);
      expect(cartela.weekly, isFalse);
    });
  });

  group('recordes', () {
    test('mais meses seguidos conta só os meses em que os dois aportaram', () {
      final moves = [
        aporte(1, 1, '2026-01-05', 100), aporte(2, 2, '2026-01-06', 100),
        aporte(3, 1, '2026-02-05', 100), aporte(4, 2, '2026-02-20', 100),
        aporte(5, 1, '2026-03-05', 100), // só ele em março: quebra
        aporte(6, 1, '2026-04-05', 100), aporte(7, 2, '2026-04-06', 100),
        aporte(8, 1, '2026-05-05', 100), aporte(9, 2, '2026-05-06', 100),
        aporte(10, 1, '2026-06-05', 100), aporte(11, 2, '2026-06-06', 100),
      ];
      expect(longestStreak(moves, const [1, 2]), 3);
      expect(longestStreak(moves, const [1]), 6);
      // dezembro e janeiro seguidos
      expect(longestStreak([aporte(1, 1, '2026-12-01', 1), aporte(2, 1, '2027-01-01', 1)], const [1]), 2);
    });

    test('mês com mais aportes, maior aporte e desafio que mais economizou', () {
      final d = dados('2026-12-13', moves: [
        aporte(1, 1, '2026-10-05', 30000), aporte(2, 2, '2026-10-06', 30000),
        aporte(3, 2, '2026-11-05', 50000),
        Movement(id: 4, personId: 1, date: '2026-11-09', type: MoveType.saque, cents: 900000),
      ], challenges: [
        desafio(1, '2026-10', 'feito', saved: 12000),
        desafio(2, '2026-11', 'feito', saved: 30000, title: 'Marmita no trabalho'),
        desafio(3, '2026-12', 'nao_deu'),
      ]);
      final r = records(d);
      expect((r.bestMonth, r.bestMonthCents), ('2026-10', 60000));
      expect((r.biggest?.id, r.biggest?.cents), (3, 50000)); // saque não conta
      expect(r.bestChallenge?.title, 'Marmita no trabalho');
      expect(r.bestStreak, 1);
    });

    test('sem registros não há recordes', () => expect(records(dados('2026-12-13')).isEmpty, isTrue));
  });

  group('medalhas', () {
    Set<String> ganhas(AppData d) => {for (final m in medals(d)) if (m.won) m.id};

    test('sem nada, nenhuma; e nenhuma medalha fala de valores', () {
      final list = medals(dados('2026-12-13'));
      expect(list.where((m) => m.won), isEmpty);
      expect(list.map((m) => m.id).toSet().length, list.length);
      for (final m in list) {
        expect('${m.title} ${m.hint}', isNot(contains('R\$')));
      }
    });

    test('desafios, volta por cima, os dois no mesmo dia e um ano de fundo', () {
      final d = dados('2027-01-10', moves: [
        aporte(1, 1, '2026-01-05', 100),
        aporte(2, 2, '2026-01-05', 100),
      ], challenges: [
        desafio(1, '2026-09', 'nao_deu'),
        desafio(2, '2026-10', 'feito'),
        desafio(3, '2026-11', 'feito'),
        desafio(4, '2026-12', 'feito'),
      ]);
      expect(ganhas(d), {'desafio1', 'desafio3', 'volta', 'juntos', 'ano'});
    });

    test('um desafio que deu certo antes de um que não deu não é volta por cima', () {
      final d = dados('2026-12-13', challenges: [desafio(1, '2026-10', 'feito'), desafio(2, '2026-11', 'nao_deu')]);
      expect(ganhas(d).contains('volta'), isFalse);
    });

    test('cartela completa e semanas guardadas', () {
      final cartela = SavingsCard(1, null, 1, const [500, 1000], {0: const CardMark(1, 1, ''), 1: const CardMark(2, 2, '')}, '2026-11-01');
      final d = dados('2026-12-13', cards: [cartela, semanas('2026-01-01', List.generate(26, (k) => k))]);
      expect(ganhas(d), containsAll(['cartela', 'semanas10', 'semanas26']));
      expect(ganhas(d).contains('semanas52'), isFalse);
    });
  });
}
