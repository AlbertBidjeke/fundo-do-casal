import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/fund_split.dart';
import 'package:fundo_casal/model.dart';

void main() {
  // viagem pausada de dez/2026 até antes de mar/2027, com R$ 1.000 do fundo quando pausou
  const viagem = SplitGoal(1, null, '2027-07', 5000, pausedFrom: '2026-12', pausedUntil: '2027-03', pausedCap: 1000);
  const carro = SplitGoal(2, null, '2028-01', 10000);

  test('pausada: fica só com o que tinha, o resto vai para a próxima meta; antes e depois da pausa, volta ao normal', () {
    final pools = {1: 4000.0, 2: 3000.0};
    final durante = splitFund([viagem, carro], pools, const SplitConfig(), month: '2027-01');
    expect(durante.of(1), closeTo(1000, 1e-9));
    expect(durante.of(2), closeTo(6000, 1e-9));
    for (final m in ['2026-11', '2027-03']) {
      final fora = splitFund([viagem, carro], pools, const SplitConfig(), month: m);
      expect(fora.of(1), closeTo(5000, 1e-9), reason: m);
      expect(fora.of(2), closeTo(2000, 1e-9), reason: m);
    }
    // sem mês (contas que não olham a data): sem pausa
    expect(splitFund([viagem, carro], pools, const SplitConfig()).of(1), closeTo(5000, 1e-9));
  });

  test('pausada na divisão por porcentagem: a parte que passa do que ela tinha vai para as outras', () {
    const cfg = SplitConfig(mode: SplitMode.porcentagem, pct: {1: 50, 2: 50});
    final s = splitFund([viagem, carro], {1: 4000.0, 2: 0}, cfg, month: '2027-02');
    expect(s.of(1), closeTo(1000, 1e-6));
    expect(s.of(2), closeTo(3000, 1e-6));
  });

  test('previsão: a meta pausada só chega depois de voltar', () {
    // R$ 4.000 hoje (dez/2026), R$ 1.000 por mês, sem rendimento
    final f = forecastSplit([viagem, carro], {1: 4000}, {1: 1000}, 0, const SplitConfig(), start: '2026-12');
    // durante a pausa (dez, jan, fev) a viagem fica em 1.000; em mar/2027 (3 meses) o fundo tem 7.000 e ela enche
    expect(f[1], 3);
    // o carro recebe o resto: 7.000 - 5.000 = 2.000 em mar; precisa de 10.000 → chega com 15.000 no fundo (11 meses)
    expect(f[2], 11);
    // sem olhar a pausa, a viagem chegaria em 1 mês
    expect(forecastSplit([viagem, carro], {1: 4000}, {1: 1000}, 0, const SplitConfig())[1], 1);
  });

  test('progresso: pausada pede por mês só depois de voltar; sem prazo não tem ritmo nem quanto por mês', () {
    final p = goalProgress(
      current: 1000,
      target: 5000,
      deadline: '2027-07',
      createdOn: '2026-06-01',
      valueAtCreation: 0,
      today: '2026-12-11',
      monthlyRate: 0,
      pausedUntil: '2027-03',
    );
    expect(p.status, GoalStatus.pausada);
    expect(p.monthsLeft, 5); // mar, abr, mai, jun e jul
    expect(p.monthlyNeeded, closeTo(800, 1e-9));
    expect(p.planned, isNull);

    final sem = goalProgress(current: 1000, target: 5000, deadline: null, createdOn: '2026-06-01', valueAtCreation: 0, today: '2026-12-11', monthlyRate: 0.01);
    expect(sem.status, GoalStatus.semPrazo);
    expect(sem.monthlyNeeded, 0);
    expect(sem.planned, isNull);
    final pronta = goalProgress(current: 5000, target: 5000, deadline: null, createdOn: '2026-06-01', valueAtCreation: 0, today: '2026-12-11', monthlyRate: 0);
    expect(pronta.status, GoalStatus.concluida);
  });

  test('do servidor: 9999-12 é sem prazo, e a pausa vem em JSON', () {
    Goal ler(Map<String, dynamic> extra) => Goal.fromJson({'id': 1, 'dono': 'casal', 'nome': 'Meta', 'alvo_centavos': 100, 'prazo': '2027-01', ...extra});
    expect(ler({'prazo': '9999-12'}).deadline, isNull);
    expect(ler({}).deadline, '2027-01');
    final g = ler({'pausa': '{"desde":"2026-12","ate":"2027-03","centavos":123400}'});
    expect(g.pause?.cents, 123400);
    expect(g.pausedIn('2026-11'), isFalse);
    expect(g.pausedIn('2026-12'), isTrue);
    expect(g.pausedIn('2027-02'), isTrue);
    expect(g.pausedIn('2027-03'), isFalse);
    expect(ler({'pausa': 'quebrado'}).pause, isNull);
    expect(ler({'pausa': null}).pausedIn('2027-01'), isFalse);
  });
}
