import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/focus.dart';

void main() {
  group('Boletim Focus', () {
    test('da resposta do Banco Central fica só a pesquisa mais recente', () {
      final f = FocusSelic.fromOlinda({
        'value': [
          {'Data': '2026-12-03', 'Reuniao': 'R1/2027', 'Mediana': 14.0},
          {'Data': '2026-12-04', 'Reuniao': 'R1/2027', 'Mediana': 13.75},
          {'Data': '2026-12-04', 'Reuniao': 'R2/2027', 'Mediana': 13.5},
        ],
      })!;
      expect(f.date, '2026-12-04');
      expect(f.byMeeting, {'R1/2027': 13.75, 'R2/2027': 13.5});
      expect(FocusSelic.fromOlinda({'value': []}), isNull);
      expect(FocusSelic.fromJson(f.toJson())?.byMeeting, f.byMeeting);
    });

    test('reuniões sem data no calendário usam o mesmo mês do ano anterior', () {
      expect(FocusSelic.decisionDay('R1/2027'), '2027-01-27');
      expect(FocusSelic.decisionDay('R3/2028'), '2028-04-28');
      expect(FocusSelic.decisionDay('X'), isNull);
    });

    test('a Selic de cada mês é a da última reunião decidida antes dele', () {
      const f = FocusSelic('2026-12-04', {'R8/2026': 13.75, 'R1/2027': 13.5, 'R2/2027': 13.0});
      expect(f.selicIn('2026-12'), 13.75); // antes da primeira: a primeira
      expect(f.selicIn('2027-01'), 13.75); // a de janeiro decide no dia 27
      expect(f.selicIn('2027-02'), 13.5);
      expect(f.selicIn('2027-04'), 13.0);
      expect(f.selicIn('2029-01'), 13.0); // depois da última: fica a última
    });

    test('com a Selic parada, o rendimento é o da própria Selic; caindo, fica menor', () {
      const flat = FocusSelic('2026-12-04', {'R8/2026': 12.0});
      expect(flat.monthlyRate('2026-12')!, closeTo(math.pow(1.12, 1 / 12) - 1, 1e-12));
      expect(flat.averageSelic('2026-12')!, closeTo(12.0, 1e-9));
      const falling = FocusSelic('2026-12-04', {'R8/2026': 13.75, 'R1/2027': 12.75, 'R3/2027': 11.75});
      final avg = falling.averageSelic('2026-12')!;
      expect(avg, lessThan(13.75));
      expect(avg, greaterThan(11.75));
    });
  });

  group('Copom', () {
    test('a semana da reunião vai de 6 dias antes até o dia da decisão', () {
      expect(copomThisWeek('2027-01-21')?.code, 'R1/2027');
      expect(copomThisWeek('2027-01-27')?.decision, '2027-01-27');
      expect(copomThisWeek('2027-01-20'), isNull);
      expect(copomThisWeek('2027-01-28'), isNull);
      expect(previousMeeting('R1/2027'), 'R8/2026');
      expect(previousMeeting('R8/2026'), isNull);
    });

    test('meio ponto a menos tira um pouco da meta e vira dias de atraso', () {
      final r = math.pow(1.1375, 1 / 12) - 1;
      final e = selicCutEffect(base: 10000, monthly: 1000, months: 12, monthlyRate: r.toDouble());
      // uns R$ 80 a menos em um ano: 10 mil inteiros e os aportes pela metade do tempo, a 0,5% a menos
      expect(e.less, closeTo(80, 15));
      expect(e.days, closeTo(e.less / (1000 * 12 / 365), 1e-9));
      expect(selicCutEffect(base: 10000, monthly: 1000, months: 12, monthlyRate: r.toDouble(), cut: 0).less, closeTo(0, 1e-9));
      expect(selicCutEffect(base: 10000, monthly: 0, months: 12, monthlyRate: r.toDouble()).days, 0);
      expect(selicCutEffect(base: 10000, monthly: 1000, months: 0, monthlyRate: r.toDouble()).less, 0);
    });
  });
}
