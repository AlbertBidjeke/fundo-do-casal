import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/chart.dart';
import 'package:fundo_casal/format.dart';
import 'package:fundo_casal/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const blue = Color(0xFF3D6FB0), pink = Color(0xFFB0507A);

  List<ChartLayer> half(List<Snapshot> pts) => [
        for (final (name, c) in [('Ana', blue), ('Bia', pink)]) ChartLayer(name, c, [for (final p in pts) Snapshot(p.date, p.invested / 2, p.gross / 2, 0)]),
      ];

  Future<void> show(WidgetTester tester, List<Snapshot> pts, {List<double>? inflation, List<ChartMark> marks = const [], ChartGoal? goal, double width = 296, double text = 1, TrailKind kind = TrailKind.couple, Color? color, Brightness brightness = Brightness.light}) async {
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      theme: buildTheme(brightness),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(text)),
        child: Scaffold(
          body: SingleChildScrollView(child: SizedBox(width: width, child: EvolutionChart(pts, kind: kind, color: color, layers: kind == TrailKind.single ? const [] : half(pts), inflation: inflation, marks: marks, goal: goal))),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  List<Snapshot> months(int n) => [for (var k = 0; k < n; k++) Snapshot(isoDate(DateTime.utc(2026, 12 + k, 0)), 200.0 * (k + 1), 205.0 * (k + 1), 0)];
  Finder month(int i) => find.byKey(ValueKey('mes-$i'));

  const two = [Snapshot('2026-11-30', 200, 201.27, 0), Snapshot('2026-12-22', 400, 403.22, 0)];

  testWidgets('dois meses: uma coluna do casal por mês, na proporção certa, e doze meses escritos', (tester) async {
    await show(tester, two);
    expect(tester.getSize(month(0)).height / tester.getSize(month(1)).height, closeTo(201.27 / 403.22, 0.01));
    expect(month(2), findsNothing);
    expect(find.text('2 de 12 meses'), findsOneWidget);
    expect(find.textContaining('201,95 a mais que em novembro'), findsOneWidget);
    for (final m in ['nov', 'dez', 'jan', 'out']) {
      expect(find.text(m), findsOneWidget);
    }
    expect(find.text('Colocado'), findsOneWidget);
    expect(find.text('No ritmo atual'), findsNothing);
  });

  testWidgets('tocar em novembro mostra novembro; tocar num mês vazio fica em hoje', (tester) async {
    await show(tester, two);
    await tester.tapAt(tester.getCenter(find.text('nov')));
    await tester.pumpAndSettle();
    expect(find.text('Fim de novembro de 2026'), findsOneWidget);
    expect(find.textContaining('a mais que em'), findsNothing);
    await tester.tapAt(tester.getCenter(find.text('ago')));
    await tester.pumpAndSettle();
    expect(find.text('Hoje, 22/12/2026'), findsOneWidget);
  });

  testWidgets('"Ganho real" só aparece quando a inflação muda alguma coisa', (tester) async {
    await show(tester, two, inflation: [200, 400]);
    expect(find.text('Ganho real'), findsNothing);
    await show(tester, two, inflation: [200, 401]);
    expect(find.text('Ganho real'), findsOneWidget);
  });

  testWidgets('depois de um ano começa outra trilha, e a antiga continua no botão', (tester) async {
    await show(tester, months(12));
    expect(find.text('1º ano'), findsNothing);
    await show(tester, months(14));
    expect(find.text('2 de 12 meses'), findsOneWidget);
    expect(month(11), findsNothing);
    expect(month(13), findsOneWidget);
    await tester.tap(find.text('1º ano'));
    await tester.pumpAndSettle();
    expect(find.text('12 de 12 meses'), findsOneWidget);
    expect(find.byIcon(Icons.workspace_premium), findsOneWidget); // ano terminado: selo dourado
    expect(month(11), findsOneWidget);
    expect(find.text('Fim de outubro de 2027'), findsOneWidget);
  });

  testWidgets('meta dentro do ano: linha, projeção e o mês da projeção ao tocar', (tester) async {
    await show(tester, two, goal: const ChartGoal('Viagem', 850, '2027-07', 66, 0.008));
    expect(find.text('Meta · Viagem'), findsOneWidget);
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
    expect(month(8), findsOneWidget); // julho, o prazo
    expect(month(9), findsNothing);
    await tester.tapAt(tester.getCenter(find.text('jul')));
    await tester.pumpAndSettle();
    expect(find.text('julho de 2027 · no ritmo atual'), findsOneWidget);
    expect(find.text('Rendimento até lá'), findsOneWidget);
  });

  testWidgets('meta longe: sem a linha nesta trilha, mas com o texto do ritmo', (tester) async {
    await show(tester, two, goal: const ChartGoal('Viagem de aniversário de casamento para o Chile', 9000, '2029-06', 200, 0.008));
    expect(find.byIcon(Icons.flag_rounded), findsNothing);
    expect(month(11), findsOneWidget);
    expect(find.textContaining('No ritmo atual ('), findsOneWidget);
    // prazo longe, mas o ritmo atual chega nela ainda nesta trilha
    await show(tester, two, goal: const ChartGoal('Viagem', 850, '2029-06', 200, 0.008));
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
    // muito tempo depois do primeiro aporte, com o prazo já nesta trilha
    await show(tester, months(30), goal: const ChartGoal('Viagem', 9000, '2029-06', 200, 0.008));
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
  });

  testWidgets('saque: o valor cai, o ponto vermelho e o motivo, uma vez só', (tester) async {
    await show(tester, const [Snapshot('2026-11-30', 400, 400, 0), Snapshot('2026-12-22', 100, 100, 0)],
        marks: const [ChartMark('2026-12-10', 'Hotel'), ChartMark('2026-12-10', 'Hotel')]);
    expect(find.textContaining('300,00 a menos que em novembro'), findsOneWidget);
    expect(find.text('Hotel'), findsOneWidget);
    expect(find.text('Mês com saque'), findsOneWidget);
  });

  testWidgets('sem dinheiro, um mês só, tela estreita, larga e letra grande: tudo cabe', (tester) async {
    await show(tester, const []);
    expect(find.text('O gráfico aparece depois do primeiro aporte.'), findsOneWidget);
    await show(tester, const [Snapshot('2026-12-22', 0, 0, 0)]);
    await show(tester, const [Snapshot('2026-12-22', 200, 200, 0)]);
    expect(find.text('1 de 12 meses'), findsOneWidget);
    for (final (w, x) in [(240.0, 1.0), (296.0, 1.6), (296.0, 2.0), (700.0, 1.0)]) {
      await show(tester, months(14), width: w, text: x, inflation: List.filled(14, 100), goal: const ChartGoal('Viagem de aniversário de casamento', 9000, '2028-06', 200, 0.008));
    }
  });

  test('a cor de cada um ocupa a parte dele na coluna', () {
    double middle(LinearGradient g) => (g.stops![1] + g.stops![2]) / 2;
    expect(middle(trailGradient(const [(blue, 200), (pink, 200)], blue)), closeTo(0.5, 0.001));
    expect(middle(trailGradient(const [(blue, 700), (pink, 300)], blue)), closeTo(0.7, 0.001));
    expect(middle(trailGradient(const [(blue, 50), (pink, 950)], blue)), closeTo(0.05, 0.001));
    // só um com dinheiro: a coluna não mostra a cor do outro
    expect(trailGradient(const [(blue, 0), (pink, 100)], blue).colors.first, pink);
    expect(trailGradient(const [(blue, 0), (pink, 0)], blue).colors.first, blue);
    expect(trailGradient(const [], pink).colors.first, pink);
  });

  test('a ponta do rendimento: pelo menos 5%, e nunca passa da coluna', () {
    for (final e in [0.0001, 0.05, 0.5, 0.99, 1.0, 1.7]) {
      final stops = soloGradient(blue, pink, e).stops!;
      expect((stops[1] + stops[2]) / 2, closeTo(1 - e.clamp(0.05, 1.0), 0.0001));
      expect(stops, [...stops]..sort());
      expect(stops.every((v) => v >= 0 && v <= 1), isTrue);
    }
    expect(soloGradient(blue, pink, 0).stops, isNull);
    expect(soloGradient(blue, pink, -0.2).stops, isNull);
  });

  testWidgets('modo discreto: nenhum valor em cima das colunas', (tester) async {
    discreet.value = true;
    addTearDown(() => discreet.value = false);
    await show(tester, two);
    expect(find.textContaining('403'), findsNothing);
  });

  testWidgets('de uma pessoa: colocado, rendeu e quanto sai se sacar; a ponta tem a cor do rendimento', (tester) async {
    await show(tester, const [Snapshot('2026-11-30', 100, 100, 0), Snapshot('2026-12-22', 200, 250, 5)], kind: TrailKind.single, color: blue);
    expect(find.text('Colocado'), findsOneWidget);
    expect(find.text('Se sacar'), findsOneWidget);
    expect(find.textContaining('245,00'), findsOneWidget);
    expect(tester.getSize(month(0)).height / tester.getSize(month(1)).height, closeTo(100 / 250, 0.01));
    LinearGradient of(int i) =>
        (tester.widget<DecoratedBox>(find.descendant(of: month(i), matching: find.byType(DecoratedBox))).decoration as BoxDecoration).gradient! as LinearGradient;
    expect((of(1).stops![1] + of(1).stops![2]) / 2, closeTo(200 / 250, 0.001)); // rendeu 50 de 250: um quinto da coluna
    expect(of(0).stops, isNull); // sem rendimento, a coluna é só da cor da pessoa
    expect(find.text('Abaixo do colocado'), findsNothing);
  });

  testWidgets('quem escolheu o dourado vê o rendimento em verde', (tester) async {
    await show(tester, const [Snapshot('2026-12-22', 200, 250, 5)], kind: TrailKind.single, color: personColors['dourado']!.light);
    final box = tester.widget<DecoratedBox>(find.descendant(of: month(0), matching: find.byType(DecoratedBox)));
    expect(((box.decoration as BoxDecoration).gradient! as LinearGradient).colors.last, const Color(0xFF1C8A57));
  });

  testWidgets('investimento que vale menos do que foi colocado: aparece o pedaço que falta', (tester) async {
    await show(tester, const [Snapshot('2026-11-30', 1000, 1000, 0), Snapshot('2026-12-22', 1000, 800, 0)], kind: TrailKind.single, color: blue, marks: const [ChartMark('2026-12-01', 'Resgate')]);
    expect(find.text('Abaixo do colocado'), findsOneWidget);
    expect(find.text('Mês com resgate'), findsOneWidget);
    expect(find.byKey(const ValueKey('falta-0')), findsNothing);
    final whole = tester.getSize(month(1)).height + tester.getSize(find.byKey(const ValueKey('falta-1'))).height;
    expect(whole, closeTo(tester.getSize(month(0)).height, 0.5));
    // perdeu tudo
    await show(tester, const [Snapshot('2026-11-30', 1000, 1000, 0), Snapshot('2026-12-22', 1000, 0, 0)], kind: TrailKind.single, color: blue);
  });

  testWidgets('de uma pessoa: sem aporte com valor, e dois saques no mesmo mês com meta', (tester) async {
    await show(tester, const [Snapshot('2026-11-30', 0, 0, 0), Snapshot('2026-12-22', 0, 0, 0)], kind: TrailKind.single);
    await show(tester, const [Snapshot('2026-12-22', 100, 100.02, 0)],
        kind: TrailKind.single,
        marks: const [ChartMark('2026-12-10', 'Hotel'), ChartMark('2026-12-12', 'Passeio'), ChartMark('2026-12-12', 'Hotel')],
        goal: const ChartGoal('Viagem', 3000, '2027-06', 200, 0.008));
    expect(find.text('Hotel\nPasseio'), findsOneWidget);
  });

  testWidgets('tudo junto: quanto é do fundo e quanto é dos outros, com letra grande e no escuro', (tester) async {
    await show(tester, two, kind: TrailKind.together, color: blue, text: 2, brightness: Brightness.dark);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Bia'), findsOneWidget);
    expect(find.text('Rendeu'), findsOneWidget);
    expect(find.text('Colocado'), findsNothing);
  });
}
