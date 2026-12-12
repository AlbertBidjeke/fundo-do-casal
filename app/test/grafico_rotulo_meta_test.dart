import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/calc.dart';
import 'package:fundo_casal/chart.dart';
import 'package:fundo_casal/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('o nome da meta e os textos dos saques no topo do gráfico', () {
    // linha da meta a 30 px do topo: o nome (16 px de altura, 80 px de largura) iria de 11 a 27 px
    test('encosta num saque da primeira ou da segunda linha que fica embaixo do nome', () {
      expect(goalLabelHitsMarks(30, 80, 16, [(row: 0, from: 50, to: 120)]), isTrue);
      expect(goalLabelHitsMarks(30, 80, 16, [(row: 1, from: 50, to: 120)]), isTrue);
    });

    test('saque longe do nome, na horizontal, não atrapalha', () {
      expect(goalLabelHitsMarks(30, 80, 16, [(row: 0, from: 150, to: 260)]), isFalse);
      expect(goalLabelHitsMarks(30, 80, 16, const []), isFalse);
    });

    test('meta no meio do gráfico: o nome fica longe dos textos do topo', () {
      expect(goalLabelHitsMarks(120, 80, 16, [(row: 0, from: 0, to: 280), (row: 1, from: 0, to: 280)]), isFalse);
    });

    test('linha a 44 px do topo: o nome (25 a 41 px) passa da primeira linha de textos, mas não da segunda', () {
      expect(goalLabelHitsMarks(44, 80, 16, [(row: 0, from: 0, to: 280)]), isFalse);
      expect(goalLabelHitsMarks(44, 80, 16, [(row: 1, from: 0, to: 280)]), isTrue);
    });
  });

  group('no gráfico desenhado', () {
    // oito meses de fundo, de maio até hoje (11/12/2026), chegando a uns R$ 1.700
    final pts = [
      for (final (i, d) in ['2026-05-31', '2026-06-30', '2026-07-31', '2026-08-31', '2026-09-30', '2026-10-31', '2026-11-30', '2026-12-11'].indexed)
        Snapshot(d, 200.0 * (i + 1), 210.0 * (i + 1), 0),
    ];
    const marks = [ChartMark('2026-08-10', 'Saque'), ChartMark('2026-11-20', 'Hotel em Santiago'), ChartMark('2026-11-25', 'Passeio')];

    Future<Alignment> goalLabel(WidgetTester tester, ChartGoal goal, {List<ChartMark> marks = const []}) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(body: SizedBox(width: 328, child: EvolutionChart(pts, marks: marks, goal: goal))),
      ));
      final chart = tester.widget<LineChart>(find.byType(LineChart));
      return chart.data.extraLinesData.horizontalLines.single.label.alignment;
    }

    testWidgets('meta bem acima do fundo, com saques no topo: o nome vai para baixo da linha', (tester) async {
      expect(await goalLabel(tester, const ChartGoal('Carro', 30000, '2027-06', 400, 0.008), marks: marks), Alignment.bottomLeft);
    });

    testWidgets('a mesma meta sem saques: o nome fica em cima da linha, como sempre', (tester) async {
      expect(await goalLabel(tester, const ChartGoal('Carro', 30000, '2027-06', 400, 0.008)), Alignment.topLeft);
    });

    testWidgets('meta no meio do gráfico, com saques: o nome fica em cima da linha', (tester) async {
      expect(await goalLabel(tester, const ChartGoal('Viagem', 1000, '2027-06', 400, 0.008), marks: marks), Alignment.topLeft);
    });
  });
}
