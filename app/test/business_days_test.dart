import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/business_days.dart';
import 'package:fundo_casal/calc.dart';

void main() {
  test('Páscoa e os feriados que dependem dela', () {
    expect(isoDate(easter(2026)), '2026-04-05');
    expect(isoDate(easter(2027)), '2027-03-28');
    final h = holidays(2026);
    expect(h, containsAll(['2026-02-16', '2026-02-17', '2026-04-03', '2026-06-04'])); // Carnaval, Sexta-feira Santa, Corpus Christi
    expect(h, containsAll(['2026-01-01', '2026-04-21', '2026-11-02', '2026-11-20', '2026-12-25']));
    expect(holidays(2027), contains('2027-02-09')); // terça de Carnaval de 2027
  });

  test('fim de semana e feriado não são dia útil', () {
    expect(isBusinessDay(DateTime.utc(2026, 12, 7)), isTrue); // segunda
    expect(isBusinessDay(DateTime.utc(2026, 12, 5)), isFalse); // sábado
    expect(isBusinessDay(DateTime.utc(2026, 11, 2)), isFalse); // Finados, segunda
  });

  test('5º dia útil pula fim de semana e feriado', () {
    expect(isoDate(reminderDate(2026, 12, 105)), '2026-12-07'); // 1º é terça: 1, 2, 3, 4, 7
    expect(isoDate(reminderDate(2027, 1, 105)), '2027-01-08'); // 1º de janeiro é feriado
    expect(isoDate(reminderDate(2026, 11, 101)), '2026-11-03'); // domingo 1º e Finados na segunda
    expect(isoDate(reminderDate(2026, 2, 105)), '2026-02-06'); // Carnaval só no dia 16
  });

  test('último dia útil volta do fim de semana', () {
    expect(isoDate(reminderDate(2026, 5, lastBusinessDay)), '2026-05-29'); // 31 é domingo
    expect(isoDate(reminderDate(2026, 12, lastBusinessDay)), '2026-12-31');
  });

  test('dia fixo continua igual e a lista vira o ano', () {
    expect(isoDate(reminderDate(2026, 12, 5)), '2026-12-05');
    final list = reminderDates('2026-12-10', 105, months: 3);
    expect(list, ['2026-12-07', '2027-01-08', '2027-02-05']);
    expect(reminderDates('2026-12-10', 5).length, 24);
  });

  test('nomes do dia do lembrete', () {
    expect(reminderLabel(5), 'Dia 5');
    expect(reminderLabel(105), '5º dia útil');
    expect(reminderLabel(lastBusinessDay), 'Último dia útil');
  });
}
