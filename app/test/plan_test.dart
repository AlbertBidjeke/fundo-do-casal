import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/plan.dart';

Goal trip({int id = 1, String owner = 'casal', String currency = 'CLP', String? country = 'CL', String? tripDate = '2027-07-12', CurrencyPlan? plan}) =>
    Goal(id, owner, 'Viagem Chile', country == null ? 'flight' : 'pais:$country', 1500000000, '2027-07', false, '2026-11-01 12:00:00', currency, null,
        tripDate, plan);

Purchase cash(int id, String date, double value, {int goal = 1, String currency = 'CLP', String item = 'moeda', double rate = 0.006}) => Purchase(
    id: id, goalId: goal, item: item, description: 'Câmbio', date: date, currency: currency, value: value, brlCents: (value * rate * 100).round(), fromFund: false);

void main() {
  test('meses do plano', () {
    expect(monthsBetween('2026-11', '2027-02'), ['2026-11', '2026-12', '2027-01', '2027-02']);
    expect(monthsBetween('2026-12', '2026-12'), ['2026-12']);
  });

  test('antes de começar: divide o total pelos meses', () {
    const plan = CurrencyPlan('CLP', 600000, '2027-01', '2027-06', 10);
    final st = planStatus(trip(), plan, const [], '2026-12-09');
    expect(st.phase, PlanPhase.before);
    expect(st.perMonth, 100000);
    expect(st.thisMonthTodo, 0);
    expect(st.reminders, ['2027-01-10', '2027-02-10', '2027-03-10', '2027-04-10', '2027-05-10', '2027-06-10']);
  });

  test('durante: o que falta dividido pelos meses que restam', () {
    const plan = CurrencyPlan('CLP', 600000, '2026-11', '2027-04', 10);
    // comprou 100 mil em novembro: faltam 500 mil em 5 meses (dez a abr)
    var st = planStatus(trip(), plan, [cash(1, '2026-11-20', 100000)], '2026-12-09');
    expect(st.phase, PlanPhase.during);
    expect(st.perMonth, 100000);
    expect(st.thisMonthTodo, 100000);
    expect(st.reminders.first, '2026-12-10');
    expect(st.reminders.length, 5);

    // comprou 60 mil em dezembro: faltam 40 mil neste mês
    st = planStatus(trip(), plan, [cash(1, '2026-11-20', 100000), cash(2, '2026-12-05', 60000)], '2026-12-09');
    expect(st.thisMonthTodo, 40000);
    expect(st.boughtThisMonth, 60000);

    // comprou o mês todo: sem lembrete em dezembro
    st = planStatus(trip(), plan, [cash(1, '2026-11-20', 100000), cash(2, '2026-12-05', 100000)], '2026-12-09');
    expect(st.thisMonthTodo, 0);
    expect(st.reminders.first, '2027-01-10');
    expect(st.byMonth, {'2026-11': 100000.0, '2026-12': 100000.0});
    expect(st.avgRate, closeTo(0.006, 1e-9));
  });

  test('o lembrete do mês já passou: fica para o mês seguinte', () {
    const plan = CurrencyPlan('CLP', 300000, '2026-12', '2027-02', 5);
    final st = planStatus(trip(), plan, const [], '2026-12-09');
    expect(st.thisMonthTodo, 100000);
    expect(st.reminders, ['2027-01-05', '2027-02-05']);
  });

  test('plano completo não lembra mais', () {
    const plan = CurrencyPlan('CLP', 200000, '2026-11', '2027-04', 10);
    final st = planStatus(trip(), plan, [cash(1, '2026-11-20', 200000)], '2026-12-09');
    expect(st.complete, isTrue);
    expect(st.progress, 1);
    expect(st.reminders, isEmpty);
  });

  test('depois do fim do plano', () {
    const plan = CurrencyPlan('CLP', 200000, '2026-08', '2026-11', 10);
    final st = planStatus(trip(), plan, [cash(1, '2026-09-20', 50000)], '2026-12-09');
    expect(st.phase, PlanPhase.after);
    expect(st.remaining, 150000);
    expect(st.reminders, isEmpty);
  });

  test('só conta moeda comprada para esta viagem, nesta moeda', () {
    const plan = CurrencyPlan('CLP', 600000, '2026-11', '2027-04', 10);
    final st = planStatus(trip(), plan, [
      cash(1, '2026-11-20', 100000),
      cash(2, '2026-11-21', 500, currency: 'USD', rate: 5.5),
      cash(3, '2026-11-22', 100000, goal: 2),
      cash(4, '2026-11-23', 100000, item: 'passeios'),
    ], '2026-12-09');
    expect(st.bought, 100000);
  });

  test('checklist sugerido com prazos pela data da ida', () {
    final items = suggestedChecklist(trip(), '2026-12-09');
    expect(items.length, 8);
    expect(items.first, ('Passaporte válido (ou RG, conforme o país)', '2027-05-13'));
    expect(items.last.$2, '2027-07-11');

    // viagem no Brasil, em reais: sem passaporte, cartão e chip
    expect(suggestedChecklist(trip(currency: 'BRL', country: 'BR'), '2026-12-09').length, 4);
    expect(suggestedChecklist(trip(currency: 'BRL', country: null), '2026-12-09').length, 4);

    // sem data da ida: sem prazos
    expect(suggestedChecklist(trip(tripDate: null), '2026-12-09').every((i) => i.$2 == null), isTrue);

    // ida daqui a 11 dias: o que já teria passado fica sem prazo
    final soon = suggestedChecklist(trip(tripDate: '2026-12-20'), '2026-12-09');
    expect(soon.first.$2, isNull); // passaporte (60 dias antes)
    expect(soon.last.$2, '2026-12-19'); // documentos offline (1 dia antes)
  });

  test('avisos do celular: só os meus prazos, sem valores', () {
    const me = Person(1, 'ele@teste', 'ele', null, 5, true, []);
    const other = Person(2, 'ela@teste', 'ela', null, 5, true, []);
    final d = AppData(
      me,
      const [me, other],
      const [],
      [
        trip(plan: const CurrencyPlan('CLP', 300000, '2026-12', '2027-02', 15)),
        trip(id: 2, owner: '2', plan: const CurrencyPlan('USD', 1000, '2026-12', '2027-02', 15)),
      ],
      const [],
      const {},
      '2026-12-09',
      const {},
      [
        Purchase(id: 7, goalId: 1, item: 'hospedagem', description: 'Hotel', date: '2026-12-01', currency: 'BRL', value: 900, brlCents: 90000, fromFund: false, cancelUntil: '2026-12-20'),
        Purchase(id: 8, goalId: 1, item: 'passeios', description: 'Passeio', date: '2026-11-01', currency: 'BRL', value: 100, brlCents: 10000, fromFund: false, cancelUntil: '2026-12-01'),
      ],
      const {},
      const [
        ChecklistItem(1, 1, 'Seguro viagem', '2027-06-27', null, null, 1),
        ChecklistItem(2, 1, 'Passaporte', '2027-05-13', '2026-12-01 10:00:00', 2, 1),
        ChecklistItem(3, 1, 'Atrasado', '2026-12-01', null, null, 1),
        ChecklistItem(4, 2, 'Da meta dela', '2027-01-10', null, null, 2),
        ChecklistItem(5, 1, 'Sem prazo', null, null, null, 1),
      ],
    );
    final list = nativeDeadlines(d);
    expect(list.where((m) => m['tipo'] == 'cancelar').map((m) => m['id']), [7]);
    expect(list.where((m) => m['tipo'] == 'tarefa').map((m) => m['id']), [1]);
    final cambio = list.where((m) => m['tipo'] == 'cambio').toList();
    expect(cambio.map((m) => m['data']), ['2026-12-15', '2027-01-15', '2027-02-15']);
    expect(cambio.every((m) => m['id'] == 1), isTrue);
    expect(cambio.first['nome'] as String, endsWith('· Viagem Chile'));
    expect(list.any((m) => '${m['nome']}'.contains(RegExp(r'\d'))), isFalse); // nada de valores no texto
  });

  test('avisos do celular: vencimento só dos meus investimentos que ainda têm dinheiro, sem valores', () {
    const me = Person(1, 'ele@teste', 'ele', null, 5, true, []);
    const other = Person(2, 'ela@teste', 'ela', null, 5, true, []);
    const created = '2026-01-10 00:00:00';
    final d = AppData(me, const [me, other], const [], const [], const [], const {}, '2026-12-11', const {}, const [], const {}, const [], const [
      Investment(1, 1, 'CDB do banco', 'pre', 12, false, null, '2027-01-15', null, created),
      Investment(2, 2, 'LCI dela', 'cdi', 95, true, null, '2027-01-20', null, created), // da outra pessoa: avisa no celular dela
      Investment(3, 1, 'CDB que já venceu', 'pre', 12, false, null, '2026-12-01', null, created),
      Investment(4, 1, 'Tesouro sem vencimento', 'selic', null, false, null, null, null, created),
      Investment(5, 1, 'CDB resgatado antes', 'pre', 12, false, null, '2027-03-01', null, created),
      Investment(6, 1, 'LCI vence hoje', 'cdi', 95, true, null, '2026-12-11', null, created),
    ]);
    final list = nativeDeadlines(d, open: (i) => i.id != 5).where((m) => m['tipo'] == 'vencimento').toList();
    expect(list.map((m) => m['id']), [1, 6]);
    expect(list.map((m) => m['data']), ['2027-01-15', '2026-12-11']);
    expect(list.map((m) => m['nome']), ['CDB do banco', 'LCI vence hoje']);
  });
}
