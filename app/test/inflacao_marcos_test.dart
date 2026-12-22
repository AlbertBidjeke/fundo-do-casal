import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/inflation.dart';
import 'package:fundo_casal/milestones.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/seen.dart';
import 'package:fundo_casal/state.dart';
import 'package:fundo_casal/summary.dart';
import 'package:fundo_casal/year_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = Person(1, 'ele@teste', 'ele', null, 5, true, []);

Movement _mov(int id, String date, MoveType t, double reais, {int person = 1}) =>
    Movement(id: id, personId: person, date: date, type: t, cents: (reais * 100).round());

/// IPCA de cada mês de [from] a [to] (AAAA-MM), todos com [v] %.
Map<String, double> _ipca(String from, String to, double v) => {for (var m = from; m.compareTo(to) <= 0; m = nextMonth(m)) m: v};

/// Selic de todos os dias úteis de 2026 e 2027 (0,04% ao dia).
List<SelicDay> _selic() => [
  for (var d = DateTime.utc(2026); d.year < 2028; d = d.add(const Duration(days: 1)))
    if (d.weekday <= 5) SelicDay(isoDate(d), 0.04),
];

Goal _goal({bool adjust = true, String? since, String currency = 'BRL', String createdAt = '2026-03-10 12:00:00'}) =>
    Goal(1, 'casal', 'Casa', 'house', 1000000, '2030-12', adjust, createdAt, currency, null, null, null, null, since);

AppState _state(String today, Map<String, double> ipca, List<Goal> goals) => AppState()
  ..data = AppData(_me, const [_me], const [], goals, const [], const {}, today, const {'USD': 5.0}, const [], const {}, const [], const [],
      const [], ipca);

void main() {
  group('metas em reais corrigidas pelo IPCA', () {
    final ipca = {..._ipca('2026-01', '2026-12', 0.5), ..._ipca('2027-01', '2027-12', 0.4)};

    test('sobe em janeiro com a inflação dos meses depois do valor, e só com o IPCA de dezembro publicado', () {
      // digitada em março: ainda nenhum janeiro
      expect(goalInflationFactor(since: '2026-03', today: '2026-12-11', ipca: ipca), 1.0);
      // janeiro de 2027: abril a dezembro de 2026 (o mês em que o valor foi digitado não conta)
      expect(goalInflationFactor(since: '2026-03', today: '2027-01-15', ipca: ipca), closeTo(math.pow(1.005, 9), 1e-12));
      // sem o IPCA de dezembro, a correção do ano espera
      expect(goalInflationFactor(since: '2026-03', today: '2027-01-05', ipca: {...ipca}..remove('2026-12')), 1.0);
      // digitada em dezembro: o primeiro ano que conta é o seguinte
      expect(goalInflationFactor(since: '2026-12', today: '2027-06-01', ipca: ipca), 1.0);
      // dois janeiros: os dois anos se somam
      expect(goalInflationFactor(since: '2026-03', today: '2028-01-20', ipca: ipca), closeTo(math.pow(1.005, 9) * math.pow(1.004, 12), 1e-12));
    });

    test('valor corrigido sobe para o real inteiro de cima, e inflação negativa não baixa a meta', () {
      expect(correctedCents(1000000, 1.0452), 1045200);
      expect(correctedCents(1000000, 1.00451), 1004600);
      expect(correctedCents(1000000, 1.0), 1000000);
      expect(correctedCents(1000000, 0.99), 1000000);
    });

    test('o app usa o valor corrigido só nas metas em reais marcadas', () {
      final f = math.pow(1.005, 9);
      final corrected = ((1000000 * f).round() + 99) ~/ 100 * 100 / 100;
      final s = _state('2027-01-15', ipca, [_goal(since: '2026-03')]);
      expect(s.goalTarget(s.data!.goals.first), corrected);
      expect(s.goalTargetBrl(s.data!.goals.first), corrected);
      // sem a marca: o valor digitado
      expect(_state('2027-01-15', ipca, [_goal(adjust: false)]).goalTarget(_goal(adjust: false)), 10000);
      // meta em dólar: o IPCA não vale
      final usd = _goal(currency: 'USD', since: '2026-03');
      final su = _state('2027-01-15', ipca, [usd]);
      expect(su.goalTarget(usd), 10000);
      expect(su.goalTargetBrl(usd), 50000);
      // sem o mês guardado (meta antiga), conta do mês em que a meta foi criada
      final old = _goal(createdAt: '2026-03-10 12:00:00');
      expect(_state('2027-01-15', ipca, [old]).goalInflation(old), closeTo(f, 1e-12));
    });

    test('mês dos preços da meta e o janeiro da primeira correção', () {
      final s = _state('2026-12-11', ipca, const []);
      expect(s.goalInflationBase(_goal(since: '2026-05')), '2026-05');
      expect(s.goalInflationBase(_goal()), '2026-03'); // meta antiga: o mês em que foi criada
      expect(s.goalInflationBase(_goal(adjust: false, since: '2026-05')), isNull);
      expect(s.goalInflationBase(_goal(currency: 'USD', since: '2026-05')), isNull);
      // o mês do valor não conta: de janeiro a novembro, sobe no janeiro seguinte; de dezembro, só no outro
      expect(firstGoalCorrection('2026-01'), '2027-01');
      expect(firstGoalCorrection('2026-11'), '2027-01');
      expect(firstGoalCorrection('2026-12'), '2028-01');
      // bate com o fator: a meta de dezembro de 2026 ainda vale o mesmo em 2027 e sobe em janeiro de 2028
      expect(goalInflationFactor(since: '2026-12', today: '2027-12-31', ipca: ipca), 1.0);
      expect(goalInflationFactor(since: '2026-12', today: '2028-01-20', ipca: ipca), closeTo(math.pow(1.004, 12), 1e-12));
    });
  });

  group('inflação em 12 meses', () {
    final ipca = _ipca('2026-01', '2027-01', 0.4);
    final selic = SelicIndex(_selic());
    final moves = [_mov(1, '2026-01-10', MoveType.aporte, 1000), _mov(2, '2026-08-05', MoveType.aporte, 500), _mov(3, '2026-09-01', MoveType.pulo, 0)];
    AppData data(String today, Map<String, double> ip) =>
        AppData(_me, const [_me], moves, const [], const [], const {}, today, const {}, const [], const {}, const [], const [], const [], ip);

    test('em fevereiro, com o IPCA de janeiro: o ano tem um mês só e os 12 meses vão de fevereiro a janeiro', () {
      final d = data('2027-02-15', ipca);
      final p = Portfolio(moves, selic, d.today);
      final year = inflationYear(d, selic, p)!;
      expect((year.from, year.to, year.yearToDate), ('2027-01', '2027-01', true));
      final twelve = inflation12Months(d, selic, p)!;
      expect((twelve.from, twelve.to, twelve.yearToDate, twelve.year), ('2026-02', '2027-01', false, 2027));
      expect(twelve.ipca, closeTo(math.pow(1.004, 12) - 1, 1e-12));
      expect(twelve.selic, closeTo(selic.factor('2026-01-31', '2027-01-31') - 1, 1e-12));
      expect(twelve.real, realGain(twelve.selic, twelve.ipca));
      expect(twelve.money, isNotNull);
    });

    test('12 meses só existem com o IPCA de todos eles (o app guarda desde janeiro de 2026)', () {
      final d = data('2026-12-11', _ipca('2026-01', '2026-11', 0.4));
      expect(inflation12Months(d, selic, null), isNull);
      // com dezembro: os 12 meses são o próprio ano
      final dec = data('2027-01-20', _ipca('2026-01', '2026-12', 0.4));
      expect(inflation12Months(dec, selic, null)!.from, '2026-01');
      expect(inflationYear(dec, selic, null)!.from, '2026-01');
      expect(prevMonth('2027-01'), '2026-12');
      expect(prevMonth('2026-10'), '2026-09');
    });
  });

  test('linha da inflação: cada aporte corrigido pelos meses seguintes, até o último IPCA publicado', () {
    final ipca = {'2026-01': 1.0, '2026-02': 1.0, '2026-03': 1.0};
    final moves = [
      _mov(1, '2026-01-10', MoveType.aporte, 1000),
      _mov(2, '2026-03-05', MoveType.saque, 100),
      _mov(3, '2026-03-20', MoveType.pulo, 0),
    ];
    final line = inflationLine(['2026-01-31', '2026-02-28', '2026-03-31', '2026-04-10'], moves, ipca)!;
    expect(line[0], closeTo(1000, 1e-9)); // o mês em que entrou não corrige
    expect(line[1], closeTo(1010, 1e-9));
    expect(line[2], closeTo(1020.1 - 100, 1e-9)); // saque desconta, sem correção no mês dele
    expect(line[3], closeTo(1020.1 - 100, 1e-9)); // abril ainda sem IPCA: fica onde estava
    // a distância até a linha é o mesmo "acima da inflação" do cartão
    final above = aboveInflation(start: 0, end: 950, flows: const [('2026-01-10', 1000), ('2026-03-05', -100)], ipca: ipca, from: '2026-01', to: '2026-03');
    expect(950 - line[2], closeTo(above, 1e-9));
    expect(inflationLine(['2026-01-31'], moves, const {}), isNull);
  });

  test('próximo marco: o mês em que chega no ritmo dos últimos 3 meses', () {
    expect(reachMonth('2026-12-11', 800, 1000, 100, 0), 'fevereiro');
    expect(reachMonth('2026-12-11', 0, 1100, 100, 0), 'novembro'); // 11 meses: ainda sem o ano
    expect(reachMonth('2026-12-11', 0, 1200, 100, 0), 'dezembro de 2027');
    expect(reachMonth('2026-12-11', 0, 2500, 100, 0), 'janeiro de 2029');
    expect(reachMonth('2026-12-11', 800, 1000, 0, 0.01), isNull); // sem aportes: sem previsão
    expect(reachMonth('2026-12-11', 0, 1000000, 10, 0), isNull); // mais de 10 anos
    final moves = [
      _mov(1, '2026-09-30', MoveType.aporte, 999), // antes de outubro: fora
      _mov(2, '2026-10-01', MoveType.aporte, 300),
      _mov(3, '2026-11-15', MoveType.aporte, 300),
      _mov(4, '2026-12-05', MoveType.aporte, 300),
      _mov(5, '2026-12-06', MoveType.saque, 200), // saque não conta no ritmo
      _mov(6, '2026-11-20', MoveType.aporte, 600, person: 2),
    ];
    expect(recentPace(moves, '2026-12-11'), 500);
    expect(recentPace(moves, '2026-12-11', personId: 1), 300);
  });

  group('trilha de 12 meses', () {
    AppState fund(String today, {List<Movement>? moves, List<Goal> goals = const []}) => AppState()
      ..data = AppData(_me, const [_me], moves ?? [_mov(1, '2026-11-05', MoveType.aporte, 100)], goals, const [], const {}, today)
      ..portfolio = Portfolio(moves ?? [_mov(1, '2026-11-05', MoveType.aporte, 100)], SelicIndex(_selic()), today);
    List<Milestone> trails(AppState s) => milestones(s).done.where((m) => m.id.startsWith('trilha:')).toList();

    test('só fica completa quando o 12º mês termina', () {
      expect(trails(fund('2026-12-22')), isEmpty);
      expect(trails(fund('2027-10-31')), isEmpty);
      final done = trails(fund('2027-11-01')).single;
      expect(done.id, 'trilha:1');
      expect(done.date, '2027-10-31');
      expect(done.detail, 'Vocês encheram as 12 colunas do 1º ano. Agora começa a trilha do 2º.');
    });

    test('comemora uma vez só', () async {
      SharedPreferences.setMockInitialValues({'marcos_vistos': <String>['rendeu:10']});
      expect((await newMilestones(fund('2027-10-31'))).map((m) => m.id), isNot(contains('trilha:1')));
      expect((await newMilestones(fund('2027-11-02'))).map((m) => m.id), contains('trilha:1'));
      expect(await newMilestones(fund('2027-11-03')), isEmpty);
    });

    test('no mesmo dia de um marco de valor, a trilha é a que aparece em destaque', () {
      final s = fund('2027-11-02', moves: [_mov(1, '2026-11-05', MoveType.aporte, 100), _mov(2, '2027-10-20', MoveType.aporte, 900)]);
      final day = milestones(s).done.where((m) => m.date == '2027-10-31').map((m) => m.id).toList();
      expect(day, containsAll(['valor:500', 'valor:1000']));
      expect(day.last, 'trilha:1');
    });
  });

  group('bolinhas', () {
    AppData on(String today, List<String> dates) =>
        AppData(_me, const [_me], [for (var i = 0; i < dates.length; i++) _mov(i + 1, dates[i], MoveType.aporte, 100)], const [], const [], const {}, today);

    test('resumo do mês e retrospectiva que o atalho mostra', () {
      expect(summaryMonth(on('2026-12-11', ['2026-05-04'])), '2026-11');
      expect(summaryMonth(on('2026-05-20', ['2026-05-04'])), isNull); // primeiro mês ainda correndo
      expect(summaryMonth(on('2026-05-20', [])), isNull);
      expect(reviewTileYear(on('2026-12-11', ['2026-05-04'])), isNull); // só de 15 de dezembro
      expect(reviewTileYear(on('2026-12-15', ['2026-05-04'])), 2026);
      expect(reviewTileYear(on('2027-01-31', ['2026-05-04'])), 2026);
      expect(reviewTileYear(on('2027-02-01', ['2026-05-04'])), isNull);
    });

    test('some depois de abrir, e abrir um mês antigo não apaga a do mais novo', () async {
      SharedPreferences.setMockInitialValues({});
      final seen = Seen();
      expect(seen.newSummary('2026-11'), isFalse); // antes de ler o celular, nada pisca
      await seen.load();
      expect(seen.newSummary('2026-11'), isTrue);
      expect(seen.newReview(2026), isTrue);
      await seen.openedSummary('2026-10');
      expect(seen.newSummary('2026-11'), isTrue);
      await seen.openedSummary('2026-11');
      expect(seen.newSummary('2026-11'), isFalse);
      await seen.openedReview(2026);
      expect(seen.newReview(2026), isFalse);
      // fica guardado no celular
      final again = Seen();
      await again.load();
      expect((again.newSummary('2026-11'), again.newSummary('2026-12'), again.newReview(2026), again.newReview(2027)), (false, true, false, true));
    });
  });
}
