import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/stale.dart';

const _me = Person(1, 'ele@teste', 'ele', null, 5, true, []);

AppData _data(
  String today, {
  String? lastSelic,
  String? lastIpca,
  DateTime? ratesAt,
  String goalCurrency = 'BRL',
}) => AppData(
  _me,
  const [_me],
  const [],
  [Goal(1, 'casal', 'Viagem', 'flight', 100000, '2027-07', false, '2026-03-01 12:00:00', goalCurrency)],
  [if (lastSelic != null) SelicDay(lastSelic, 0.05)],
  const {},
  today,
  const {},
  const [],
  const {},
  const [],
  const [],
  const [],
  {?lastIpca: 0.3},
  const {},
  const [],
  ratesAt,
);

List<String> _what(AppData d, {DateTime? now}) => [for (final x in staleData(d, now: now)) x.what];

void main() {
  test('Selic: avisa com 3 dias úteis sem a taxa, contando feriados', () {
    // sexta 11/12: a de quinta é a esperada; da segunda 07/12 faltam terça, quarta e quinta
    expect(_what(_data('2026-12-11', lastSelic: '2026-12-10', lastIpca: '2026-10')), isEmpty);
    expect(_what(_data('2026-12-11', lastSelic: '2026-12-08', lastIpca: '2026-10')), isEmpty);
    final d = _data('2026-12-11', lastSelic: '2026-12-07', lastIpca: '2026-10');
    expect(_what(d), ['Selic']);
    expect(staleData(d).single.text, contains('desde 07/12/2026'));
    // segunda 23/11: sexta 20/11 é feriado, então a de quinta 19/11 ainda é a última que devia ter
    expect(_what(_data('2026-11-23', lastSelic: '2026-11-19', lastIpca: '2026-10')), isEmpty);
  });

  test('IPCA: o do mês passado conta a partir do dia 16', () {
    // 11/12: o de novembro ainda não precisa ter saído; o de outubro, sim
    expect(_what(_data('2026-12-11', lastSelic: '2026-12-10', lastIpca: '2026-10')), isEmpty);
    final d = _data('2026-12-11', lastSelic: '2026-12-10', lastIpca: '2026-09');
    expect(_what(d), ['IPCA']);
    expect(staleData(d).single.text, 'O IPCA não atualiza: o último é o de setembro de 2026, e o de outubro de 2026 já saiu.');
    // 16/12: o de novembro já devia ter saído
    expect(_what(_data('2026-12-16', lastSelic: '2026-12-15', lastIpca: '2026-10')), ['IPCA']);
    // os dados começam em 2026: em janeiro ainda não há IPCA para cobrar
    expect(_what(_data('2026-01-20', lastSelic: '2026-01-19')), isEmpty);
    expect(_what(_data('2026-02-16', lastSelic: '2026-02-13')), ['IPCA']);
  });

  test('cotações: avisa depois de 2 dias, e só quem usa outra moeda', () {
    final at = DateTime(2026, 12, 8, 12, 0);
    final now = DateTime(2026, 12, 11, 12, 1);
    final usd = _data('2026-12-11', lastSelic: '2026-12-10', lastIpca: '2026-10', ratesAt: at, goalCurrency: 'USD');
    expect(_what(usd, now: now), ['Cotações']);
    expect(staleData(usd, now: now).single.text, contains('desde 08/12/2026 às 12:00'));
    expect(_what(usd, now: DateTime(2026, 12, 10, 11, 0)), isEmpty);
    // só em reais: cotação parada não muda nada para vocês
    expect(_what(_data('2026-12-11', lastSelic: '2026-12-10', lastIpca: '2026-10', ratesAt: at), now: now), isEmpty);
  });
}
