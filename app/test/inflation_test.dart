import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/chart.dart';
import 'package:fundo_casal/deadline.dart';
import 'package:fundo_casal/inflation.dart';

void main() {
  test('IPCA acumulado multiplica os meses e falha se faltar um mês', () {
    final ipca = {'2026-01': 1.0, '2026-02': 1.0, '2026-04': 0.5};
    expect(ipcaBetween(ipca, '2026-01', '2026-02'), closeTo(0.0201, 1e-9));
    expect(ipcaBetween(ipca, '2026-01', '2026-04'), isNull); // falta março
    expect(ipcaBetween(ipca, '2026-03', '2026-02'), 0); // intervalo vazio
    expect(lastIpcaMonth(ipca), '2026-04');
    expect(lastIpcaMonth(const {}), isNull);
    expect(nextMonth('2026-12'), '2027-01');
    expect(nextMonth('2026-09'), '2026-10');
  });

  test('ganho real desconta a inflação do rendimento', () {
    expect(realGain(0.12, 0.04), closeTo(0.076923, 1e-6));
    expect(realGain(0.03, 0.05), lessThan(0));
  });

  test('dinheiro acima da inflação corrige o saldo inicial e cada aporte pelo IPCA até o fim', () {
    final ipca = {'2026-01': 1.0, '2026-02': 1.0, '2026-03': 1.0};
    // R$ 1.000 no começo do ano: corrigido por 3 meses = 1.030,30
    expect(aboveInflation(start: 1000, end: 1040, flows: const [], ipca: ipca, from: '2026-01', to: '2026-03'), closeTo(9.699, 0.001));
    // aporte de R$ 100 em fevereiro: corrigido só por março (o mês em que entrou não conta)
    expect(aboveInflation(start: 0, end: 102, flows: const [('2026-02-10', 100)], ipca: ipca, from: '2026-01', to: '2026-03'), closeTo(1.0, 1e-9));
    // saque entra negativo
    expect(aboveInflation(start: 1000, end: 930, flows: const [('2026-03-05', -100)], ipca: ipca, from: '2026-01', to: '2026-03'), closeTo(-0.30, 0.001));
  });

  test('prazo: meses e dias que faltam, em português', () {
    expect(timeLeft('2026-12-10', '2027-07-31'), 'faltam 7 meses');
    expect(timeLeft('2026-12-10', '2027-01-09'), 'faltam 30 dias');
    expect(timeLeft('2026-12-10', '2026-12-11'), 'falta 1 dia');
    expect(timeLeft('2026-12-10', '2026-12-10'), 'é hoje');
    expect(timeLeft('2026-12-10', '2026-11-30'), 'prazo passou');
    expect(timeLeft('2026-12-10', '2027-12-31'), 'falta 1 ano');
    expect(timeLeft('2026-12-10', '2028-03-31'), 'faltam 1 ano e 3 meses');
    expect(timeLeft('2026-12-10', '2029-01-15'), 'faltam 2 anos e 1 mês');
    expect(timeLeft('2026-12-10', '2027-02-11'), 'faltam 2 meses');
    expect(lastDayOf('2027-02'), '2027-02-28');
    final info = deadlineInfo('2026-12-10', '2027-07', tripDate: '2027-07-12');
    expect(info.when, 'ida 12/07/2027');
    expect(info.tone, DeadlineTone.ok);
    expect(deadlineInfo('2026-12-10', '2027-02').tone, DeadlineTone.soon);
    expect(deadlineInfo('2026-12-10', '2026-11').tone, DeadlineTone.passed);
  });

  test('gráfico: saque fica no dia certo entre os fins de mês', () {
    const pts = [Snapshot('2026-10-31', 0, 0, 0), Snapshot('2026-11-30', 0, 0, 0), Snapshot('2026-12-10', 0, 0, 0)];
    expect(chartX(pts, '2026-11-15'), closeTo(0.5, 1e-9)); // metade de novembro
    expect(chartX(pts, '2026-12-09'), closeTo(1.9, 1e-9)); // 9 de 10 dias de dezembro
    expect(chartX(pts, '2026-10-05'), 0); // mês do primeiro ponto
    expect(chartX(pts, '2026-09-20'), isNull); // antes do período
    expect(chartX(pts, '2026-12-20'), isNull); // depois de hoje
  });

  test('pontos de uma pessoa alinhados às datas do casal', () {
    const base = [Snapshot('2026-10-31', 1, 1, 0), Snapshot('2026-11-30', 2, 2, 0)];
    const mine = [Snapshot('2026-11-30', 5, 6, 0)];
    final a = alignTo(base, mine);
    expect(a.map((s) => s.gross), [0, 6]);
    expect(a.first.date, '2026-10-31');
  });
}
