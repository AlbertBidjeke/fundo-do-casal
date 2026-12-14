// Ideias 138 (surpresa que se revela no dia) e 140 (preço do desejo conferido de tempos em tempos).
import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/couple_dates.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/screens/couple_goals_cards.dart';
import 'package:fundo_casal/screens/goal_timeline.dart';

const ele = Person(1, 'ele@teste', 'ele', null, 5, true, []);
const ela = Person(2, 'ela@teste', 'ela', null, 5, true, [], birthday: '02-29');

AppData _data({String today = '2027-01-20', List<Goal> goals = const []}) => AppData(ele, const [ele, ela], const [], goals, const [], const {},
    today, const {}, const [], const {}, const [], const [], const [], const {}, const {}, const [], null, const [], const [], const [], const [], const []);

Goal _goal(int id, String owner, {String? occasion, bool secret = false, String? revealedAt}) => Goal(id, owner, 'Colar', 'redeem', 50000,
    '2027-03', false, '2027-01-01', 'BRL', null, null, null, null, null, null, secret, occasion, revealedAt);

void main() {
  test('dia da revelação: o aniversário no ano da ocasião (29/02 fora do bissexto cai em 01/03)', () {
    final d = _data();
    expect(revealDay(d, _goal(1, '1', occasion: 'aniv:2:2027', secret: true)), '2027-03-01');
    expect(revealDay(d, _goal(1, '1', occasion: 'aniv:2:2028', secret: true)), '2028-02-29');
    expect(revealDay(d, _goal(1, '1', secret: true)), isNull, reason: 'sem data do casal, só revela na mão');
    expect(revealDay(d, _goal(1, '1', occasion: 'aniv:2:2027')), isNull, reason: 'já revelada');
    expect(dayInYear(2027, '12-25'), '2027-12-25');
  });

  test('comemoração: só a surpresa revelada há até 7 dias e ainda não fechada', () {
    final goals = [
      _goal(1, '1', revealedAt: '2027-01-18'),
      _goal(2, '1', revealedAt: '2027-01-01'), // faz 19 dias
      _goal(3, '1', revealedAt: '2027-01-20', secret: true), // voltou a ser secreta
      _goal(4, 'casal', revealedAt: '2027-01-20'),
      _goal(5, '2', revealedAt: '2027-01-13'), // 7 dias: ainda vale
    ];
    expect([for (final g in freshReveals(_data(goals: goals), {})) g.id], [1, 5]);
    expect([for (final g in freshReveals(_data(goals: goals), {'1'})) g.id], [5]);
  });

  test('preço do desejo: pede conferência depois de 60 dias', () {
    Wish w({int? price = 90000, String created = '2026-10-01 10:00:00', String? pricedAt}) =>
        Wish(1, 'Bicicleta', price, null, null, 2, const [2], created, pricedAt);
    expect(stalePriceAge(w(), '2026-11-30'), isNull); // 60 dias
    expect(stalePriceAge(w(), '2026-12-01'), 61);
    expect(stalePriceAge(w(pricedAt: '2026-11-20'), '2026-12-01'), isNull, reason: 'conferido há pouco');
    expect(stalePriceAge(w(price: null), '2027-12-01'), isNull, reason: 'sem preço não há o que conferir');
    expect([ageText(61), ageText(95), ageText(400), ageText(800)], ['2 meses', '3 meses', '1 ano', '2 anos']);
  });

  test('linha do tempo: a outra Selic só aparece quando muda o mês', () {
    final g = _goal(1, 'casal');
    expect(TimelineStop(g, 5, false, hasOther: true, other: 6).otherDiffers, isTrue);
    expect(TimelineStop(g, 5, false, hasOther: true, other: 5).otherDiffers, isFalse);
    expect(TimelineStop(g, 5, false, other: 7).otherDiffers, isFalse, reason: 'sem o Focus no celular');
    expect(TimelineStop(g, 0, true, hasOther: true, other: 3).otherDiffers, isFalse, reason: 'já chegou');
  });
}
