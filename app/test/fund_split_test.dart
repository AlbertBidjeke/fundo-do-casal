import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/fund_split.dart';

void main() {
  const viagem = SplitGoal(1, null, '2027-07', 5000);
  const reserva = SplitGoal(2, null, '2028-01', 10000);
  const notebook = SplitGoal(3, 1, '2027-03', 3000); // só da pessoa 1

  test('por ordem: a meta de prazo mais perto enche primeiro e nenhum real conta duas vezes', () {
    final s = splitFund([reserva, viagem], {1: 4000, 2: 3000}, const SplitConfig());
    expect(s.of(1), closeTo(5000, 1e-9));
    expect(s.of(2), closeTo(2000, 1e-9));
    expect(s.free, closeTo(0, 1e-9));
  });

  test('por ordem: a ordem escolhida pelo casal vale mais que o prazo', () {
    final s = splitFund([viagem, reserva], {1: 4000, 2: 3000}, const SplitConfig(order: [2]));
    expect(s.of(2), closeTo(7000, 1e-9));
    expect(s.of(1), 0);
  });

  test('meta de uma pessoa só usa o dinheiro dela; a do casal usa o dos dois na proporção de cada um', () {
    final a = splitFund([viagem, notebook], {1: 4000, 2: 3000}, const SplitConfig(order: [3, 1]));
    expect(a.of(3), closeTo(3000, 1e-9));
    expect(a.of(1), closeTo(4000, 1e-9));
    expect(a.free, closeTo(0, 1e-9));
    // viagem primeiro: sai 4/7 do dinheiro da pessoa 1 e 3/7 da pessoa 2
    final b = splitFund([viagem, notebook], {1: 4000, 2: 3000}, const SplitConfig(order: [1, 3]));
    expect(b.of(1), closeTo(5000, 1e-9));
    expect(b.of(3), closeTo(4000 - 5000 * 4 / 7, 1e-6));
    expect(b.freeByPerson[2], closeTo(3000 - 5000 * 3 / 7, 1e-6));
    expect(b.freeByPerson[1], closeTo(0, 1e-6));
  });

  test('meta que já tem tudo (comprado ou em outro investimento) não usa o fundo; o que ninguém precisa fica livre', () {
    final s = splitFund([const SplitGoal(1, null, '2027-07', 0), const SplitGoal(2, null, '2028-01', 1000)], {1: 3000, 2: 0}, const SplitConfig());
    expect(s.of(1), 0);
    expect(s.of(2), closeTo(1000, 1e-9));
    expect(s.free, closeTo(2000, 1e-9));
  });

  test('por porcentagem: a parte que uma meta não precisa vai para as outras', () {
    final s = splitFund([viagem, reserva], {1: 6000, 2: 4000}, const SplitConfig(mode: SplitMode.porcentagem, pct: {1: 60, 2: 40}));
    expect(s.of(1), closeTo(5000, 1e-6)); // queria 6.000, só precisa de 5.000
    expect(s.of(2), closeTo(5000, 1e-6)); // 4.000 + os 1.000 que sobraram
    expect(s.free, closeTo(0, 1e-6));
  });

  test('por porcentagem: o que fica fora das porcentagens fica livre', () {
    final s = splitFund([const SplitGoal(1, null, '2027-07', 8000), reserva], {1: 10000}, const SplitConfig(mode: SplitMode.porcentagem, pct: {1: 50}));
    expect(s.of(1), closeTo(5000, 1e-6));
    expect(s.of(2), 0);
    expect(s.free, closeTo(5000, 1e-6));
  });

  test('por porcentagem: meta de uma pessoa nunca passa do dinheiro dela, e a do casal usa o que sobra dos dois', () {
    final s = splitFund(
      [const SplitGoal(1, null, '2027-07', 99999), const SplitGoal(3, 1, '2027-03', 99999)],
      {1: 600, 2: 400},
      const SplitConfig(mode: SplitMode.porcentagem, pct: {1: 40, 3: 60}),
    );
    expect(s.of(3), closeTo(600, 1e-6));
    expect(s.of(1), closeTo(400, 1e-6));
    final pouco = splitFund([const SplitGoal(3, 1, '2027-03', 99999)], {1: 100, 2: 900}, const SplitConfig(mode: SplitMode.porcentagem, pct: {3: 50}));
    expect(pouco.of(3), closeTo(100, 1e-6)); // 50% seriam 500, mas a pessoa 1 só tem 100
  });

  test('previsão: por ordem a segunda meta só começa depois da primeira; por porcentagem as duas andam juntas', () {
    const a = SplitGoal(1, null, '2027-07', 1000), b = SplitGoal(2, null, '2028-01', 1000);
    final ordem = forecastSplit([a, b], {1: 0, 2: 0}, {1: 100, 2: 100}, 0, const SplitConfig());
    expect(ordem[1], 5);
    expect(ordem[2], 10);
    final pct = forecastSplit([a, b], {1: 0, 2: 0}, {1: 100, 2: 100}, 0, const SplitConfig(mode: SplitMode.porcentagem, pct: {1: 50, 2: 50}));
    expect(pct[1], 10);
    expect(pct[2], 10);
    final extra = forecastSplit([a, b], {1: 0, 2: 0}, {1: 100, 2: 100}, 0, const SplitConfig(), extra: {1: 600});
    expect(extra[1], 2); // 600 agora + 200 por mês
    final nunca = forecastSplit([a], {1: 0}, {1: 0}, 0, const SplitConfig());
    expect(nunca[1], isNull);
    final pronta = forecastSplit([const SplitGoal(1, null, '2027-07', 0)], {1: 0}, {1: 0}, 0, const SplitConfig());
    expect(pronta[1], 0);
  });

  test('a escolha guardada no servidor volta igual; texto estragado vira o padrão', () {
    const cfg = SplitConfig(mode: SplitMode.porcentagem, order: [2, 1], pct: {1: 70, 2: 30});
    final back = SplitConfig.parse('{"modo":"porcentagem","ordem":[2,1],"pct":{"1":70,"2":30}}');
    expect(back.mode, cfg.mode);
    expect(back.order, cfg.order);
    expect(back.pct, cfg.pct);
    expect(cfg.toJson()['pct'], {'1': 70.0, '2': 30.0});
    expect(SplitConfig.parse('{oops').mode, SplitMode.ordem);
    expect(SplitConfig.parse(null).order, isEmpty);
  });

  test('meta secreta fica com a sobra: as outras metas saem iguais nos dois celulares', () {
    // pessoa 1 tem meta secreta (id 9); o celular da pessoa 2 não a conhece
    const casal = SplitGoal(1, null, '2027-06', 1000);
    const dele = SplitGoal(2, 1, '2027-03', 500);
    const segredo = SplitGoal(9, 1, '2027-01', 800, secret: true);
    final pools = {1: 2000.0, 2: 1500.0};
    for (final cfg in [
      const SplitConfig(order: [9, 1, 2]),
      const SplitConfig(mode: SplitMode.porcentagem, pct: {9: 50, 1: 30, 2: 20}),
    ]) {
      final dono = splitFund([casal, dele, segredo], pools, cfg);
      final outra = splitFund([casal, dele], pools, cfg);
      expect(dono.of(1), closeTo(outra.of(1), 1e-9));
      expect(dono.of(2), closeTo(outra.of(2), 1e-9));
      // a surpresa usa só o que sobrou do dinheiro do dono
      expect(dono.of(9), greaterThan(0));
      expect(dono.of(9), closeTo(math.min(800, outra.freeByPerson[1]!), 1e-9));
      expect(dono.freeByPerson[2], closeTo(outra.freeByPerson[2]!, 1e-9));
    }
  });
}
