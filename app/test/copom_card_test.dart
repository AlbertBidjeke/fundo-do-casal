import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/focus.dart';
import 'package:fundo_casal/format.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/screens/copom_card.dart';
import 'package:fundo_casal/screens/rate_choice.dart';
import 'package:fundo_casal/state.dart';
import 'package:fundo_casal/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = Person(1, 'ele@teste', 'ele', null, 5, true, []);

/// Selic de 13,75% ao ano em todos os dias úteis de 2026 e 2027.
List<SelicDay> _selic() => [
  for (var d = DateTime.utc(2026); d.year < 2028; d = d.add(const Duration(days: 1)))
    if (d.weekday <= 5) SelicDay(isoDate(d), 0.0510),
];

AppState _state(String today) {
  final moves = [
    for (final (i, date) in ['2026-10-05', '2026-11-05', '2026-12-05', '2027-01-05'].indexed)
      Movement(id: i + 1, personId: 1, date: date, type: MoveType.aporte, cents: 200000),
  ];
  final d = AppData(_me, const [_me], moves, [Goal(1, 'casal', 'Viagem', 'flight', 2000000, '2027-12', false, '2026-10-01 12:00:00')], _selic(),
      const {}, today);
  final s = AppState()..data = d;
  s.selic = SelicIndex(d.selic);
  s.portfolio = Portfolio(d.movements, s.selic!, d.today);
  s.focus = const FocusSelic('2027-01-22', {'R8/2026': 13.75, 'R1/2027': 13.5, 'R2/2027': 13.0});
  return s;
}

Future<void> _pump(WidgetTester tester, Widget w) => tester.pumpWidget(MaterialApp(theme: buildTheme(Brightness.dark), home: Scaffold(body: ListView(children: [w]))));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    discreet.value = false;
  });

  testWidgets('na semana do Copom: o dia, o que o mercado espera e quanto a viagem atrasa', (tester) async {
    await _pump(tester, CopomCard(_state('2027-01-25')));
    expect(find.text('Semana do Copom'), findsOneWidget);
    expect(find.text('O Banco Central decide a Selic na quarta, 27/01.'), findsOneWidget);
    expect(find.text('O mercado espera a Selic em 13,5% (queda de 0,25 ponto), pelo Boletim Focus.'), findsOneWidget);
    expect(find.textContaining('Se a Selic cair 0,5 ponto, Viagem chega uns'), findsOneWidget);
    expect(find.textContaining('Dá para compensar com R\$'), findsOneWidget);
  });

  testWidgets('no modo discreto, o atraso aparece sem o valor', (tester) async {
    discreet.value = true;
    await _pump(tester, CopomCard(_state('2027-01-27')));
    expect(find.textContaining('hoje, no começo da noite'), findsOneWidget);
    expect(find.textContaining('R\$'), findsNothing);
    discreet.value = false;
  });

  testWidgets('fora da semana do Copom o cartão não aparece', (tester) async {
    await _pump(tester, CopomCard(_state('2027-01-12')));
    expect(find.text('Semana do Copom'), findsNothing);
  });

  testWidgets('a escolha da Selic troca o rendimento das projeções', (tester) async {
    final s = _state('2027-01-12');
    final today = s.monthlyRate;
    await _pump(tester, RateChoice(s));
    expect(find.textContaining('Hoje ·'), findsOneWidget);
    await tester.tap(find.textContaining('Focus ·'));
    await tester.pumpAndSettle();
    expect(s.useFocus, isTrue);
    expect(s.monthlyRate, lessThan(today)); // o mercado espera juros caindo
    expect(s.monthlyRate, s.focusMonthlyRate);
  });
}
