import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/chart.dart';
import 'package:fundo_casal/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const blue = Color(0xFF3D6FB0), pink = Color(0xFFB0507A);

  Future<void> show(WidgetTester tester, List<Snapshot> pts, {List<double>? inflation, List<ChartMark> marks = const [], ChartGoal? goal}) =>
      tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 296,
              child: EvolutionChart(pts, inflation: inflation, marks: marks, goal: goal, layers: [
                for (final (name, c) in [('Ana', blue), ('Bia', pink)])
                  ChartLayer(name, c, [for (final p in pts) Snapshot(p.date, p.invested / 2, p.gross / 2, 0)]),
              ]),
            ),
          ),
        ),
      ));

  double heightOf(WidgetTester tester, int month, [int layer = 0]) => tester.getSize(find.byKey(ValueKey('faixa-$month-$layer'))).height;

  const two = [Snapshot('2026-11-30', 200, 200, 0), Snapshot('2026-12-21', 400, 403.22, 0)];

  testWidgets('cada mês com o seu valor: novembro não aparece com o dinheiro de dezembro', (tester) async {
    await show(tester, two);
    await tester.pumpAndSettle();
    expect(find.text('R\$ 200'), findsOneWidget);
    expect(find.text('R\$ 403'), findsOneWidget);
    expect(heightOf(tester, 0) / heightOf(tester, 1), closeTo(200 / 403.22, 0.02));
  });

  testWidgets('tocar em novembro mostra o fim de novembro', (tester) async {
    await show(tester, two);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('R\$ 200')));
    await tester.pump();
    expect(find.text('Fim de novembro de 2026'), findsOneWidget);
  });

  testWidgets('"Ganho real" só aparece quando a inflação muda alguma coisa', (tester) async {
    await show(tester, two, inflation: [200, 400]);
    await tester.pumpAndSettle();
    expect(find.text('Ganho real'), findsNothing);
    await show(tester, two, inflation: [200, 401]);
    await tester.pumpAndSettle();
    expect(find.text('Ganho real'), findsOneWidget);
  });

  testWidgets('um mês só, muitos meses, saque e meta com projeção: tudo cabe', (tester) async {
    await show(tester, const [Snapshot('2026-12-21', 200, 200, 0)]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final many = [for (var k = 0; k < 30; k++) Snapshot(isoDate(DateTime.utc(2026, 2 + k, 0)), 200.0 * (k + 1), 205.0 * (k + 1), 0)];
    await show(tester, many, marks: const [ChartMark('2026-05-10', 'Hotel')], goal: const ChartGoal('Viagem de aniversário de casamento para o Chile', 9000, '2029-06', 200, 0.008));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Mês com saque'), findsOneWidget);
    expect(find.text('No ritmo atual'), findsOneWidget);
  });

  Future<void> showOne(WidgetTester tester, List<Snapshot> pts, {List<ChartMark> marks = const [], ChartGoal? goal}) => tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: SingleChildScrollView(child: SizedBox(width: 296, child: EvolutionChart(pts, color: blue, marks: marks, goal: goal)))),
      ));

  testWidgets('de uma pessoa: cada mês com o seu valor, dividido entre o colocado e o que rendeu', (tester) async {
    await showOne(tester, const [Snapshot('2026-11-30', 100, 100, 0), Snapshot('2026-12-22', 200, 250, 5)]);
    await tester.pumpAndSettle();
    expect(find.text('R\$ 100'), findsOneWidget);
    expect(find.text('R\$ 250'), findsOneWidget);
    expect(find.text('Se sacar'), findsOneWidget);
    expect(heightOf(tester, 0) / heightOf(tester, 1), closeTo(100 / 200, 0.02));
    expect(find.text('Abaixo do colocado'), findsNothing);
  });

  testWidgets('investimento que vale menos do que foi colocado: aparece o pedaço que falta', (tester) async {
    await showOne(tester, const [Snapshot('2026-11-30', 1000, 1000, 0), Snapshot('2026-12-22', 1000, 800, 0)], marks: const [ChartMark('2026-12-01', 'Resgate')]);
    await tester.pumpAndSettle();
    expect(find.text('Abaixo do colocado'), findsOneWidget);
    expect(find.text('Mês com resgate'), findsOneWidget);
    expect(heightOf(tester, 1) / heightOf(tester, 0), closeTo(0.8, 0.02));
  });

  testWidgets('de uma pessoa: sem dinheiro nenhum, um mês só, e dois saques no mesmo mês com meta', (tester) async {
    await showOne(tester, const []);
    await tester.pumpAndSettle();
    expect(find.text('O gráfico aparece depois do primeiro aporte.'), findsOneWidget);
    await showOne(tester, const [Snapshot('2026-11-30', 0, 0, 0), Snapshot('2026-12-22', 0, 0, 0)]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await showOne(tester, const [Snapshot('2026-12-22', 100, 100.02, 0)],
        marks: const [ChartMark('2026-12-10', 'Hotel'), ChartMark('2026-12-12', 'Passeio'), ChartMark('2026-12-12', 'Hotel')], goal: const ChartGoal('Viagem', 3000, '2027-06', 200, 0.008));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Hotel\nPasseio'), findsOneWidget);
  });

  testWidgets('quem escolheu o dourado vê o rendimento em verde', (tester) async {
    final golden = personColors['dourado']!.light;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: SizedBox(width: 296, child: EvolutionChart(const [Snapshot('2026-12-22', 200, 250, 5)], color: golden))),
    ));
    await tester.pumpAndSettle();
    Finder dot(Color c) => find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).color == c && (w.decoration! as BoxDecoration).shape == BoxShape.circle);
    expect(dot(golden), findsOneWidget);
    expect(dot(const Color(0xFF1C8A57)), findsOneWidget);
  });

  testWidgets('quanto mudou no mês: para cima, para baixo e nada no primeiro mês', (tester) async {
    await showOne(tester, const [Snapshot('2026-10-31', 100, 100, 0), Snapshot('2026-11-30', 300, 300, 0), Snapshot('2026-12-22', 250, 250, 0)]);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    expect(find.textContaining('50,00 no mês'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('R\$ 100')));
    await tester.pumpAndSettle();
    expect(find.textContaining('no mês'), findsNothing);
  });

  testWidgets('com muitos meses, o mês escolhido sempre tem o nome embaixo', (tester) async {
    await showOne(tester, const [Snapshot('2026-11-30', 100, 100, 0), Snapshot('2026-12-22', 200, 202, 0)], goal: const ChartGoal('Viagem', 850, '2027-07', 66, 0.008));
    await tester.pumpAndSettle();
    expect(find.text('dez/26'), findsOneWidget);
    expect(find.text('nov/26'), findsNothing); // encostaria no de dezembro
  });
}
