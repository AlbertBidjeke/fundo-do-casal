import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import 'calc.dart';
import 'format.dart';
import 'theme.dart';

/// Acontecimento marcado no gráfico no dia em que aconteceu (saque, resgate).
class ChartMark {
  final String date; // AAAA-MM-DD
  final String label;
  const ChartMark(this.date, this.label);
}

/// Meta no gráfico: a linha do quanto o fundo precisa ter e a projeção no ritmo atual até o prazo.
class ChartGoal {
  final String name;
  /// Quanto o fundo precisa ter no prazo: a meta menos o que já foi pago por ela ou está guardado em outro lugar.
  final double level;
  final String deadline; // AAAA-MM
  /// Ritmo atual: média de aportes por mês.
  final double monthly;
  /// Rendimento esperado ao mês.
  final double rate;
  const ChartGoal(this.name, this.level, this.deadline, this.monthly, this.rate);
}

/// Faixa de uma pessoa no gráfico do casal (áreas empilhadas), com um ponto para cada ponto do gráfico.
class ChartLayer {
  final String name;
  final Color color;
  final List<Snapshot> points;
  const ChartLayer(this.name, this.color, this.points);
}

/// Alinha os pontos de uma pessoa às datas do gráfico do casal (antes de ela começar, zero).
List<Snapshot> alignTo(List<Snapshot> base, List<Snapshot> mine) {
  final byDate = {for (final s in mine) s.date: s};
  return [for (final b in base) byDate[b.date] ?? Snapshot(b.date, 0, 0, 0)];
}

/// Posição no eixo do tempo de uma data, entre os pontos de fim de mês (null se fica fora do período mostrado).
double? chartX(List<Snapshot> pts, String date) {
  for (var i = 0; i < pts.length; i++) {
    if (pts[i].date.compareTo(date) < 0) continue;
    if (i == 0) return date.substring(0, 7) == pts[0].date.substring(0, 7) ? 0 : null;
    final prev = pts[i - 1].date;
    final span = daysBetween(prev, pts[i].date);
    return i - 1 + (span <= 0 ? 1.0 : (daysBetween(prev, date) / span).clamp(0.0, 1.0));
  }
  return null;
}

/// Onde fica o texto de um saque no topo do gráfico: a linha (0 em cima, 1 logo abaixo) e de onde até onde ele vai.
typedef MarkLabelBox = ({int row, double from, double to});

/// Espaço do eixo dos valores (à esquerda) e dos meses (embaixo).
const _axisW = 44.0, _bottomH = 28.0;

/// Distância entre a primeira e a segunda linha de textos dos saques.
const _markRowStep = 15.0;

/// Nome da meta: começa 2 px depois do eixo e fica 3 px acima (ou abaixo) da linha tracejada.
const _goalLabelLeft = 2.0, _goalLabelGap = 3.0;

/// Se o nome da meta, desenhado em cima da linha dela, encostaria no texto de algum saque. Acontece quando a meta é
/// o ponto mais alto do gráfico: a linha dela fica no topo, na mesma faixa dos textos dos saques. [lineTop]: distância
/// da linha da meta ao topo do gráfico; [goalW] e [textH]: largura do nome e altura do texto.
bool goalLabelHitsMarks(double lineTop, double goalW, double textH, List<MarkLabelBox> marks) {
  const room = 4.0; // folga, para os textos não ficarem colados
  final top = lineTop - _goalLabelGap - textH, bottom = lineTop - _goalLabelGap;
  return marks.any((m) {
    final markTop = m.row * _markRowStep;
    return markTop < bottom + room &&
        markTop + textH + room > top &&
        m.from < _goalLabelLeft + goalW + room &&
        m.to + room > _goalLabelLeft;
  });
}

/// Evolução patrimonial em degraus (um degrau por mês). Em cima, o valor do mês sob o dedo (ou de hoje).
/// Opcional: saques marcados no dia certo, a meta com a projeção no ritmo atual e, no casal, uma faixa por pessoa e
/// a linha da inflação.
class EvolutionChart extends StatefulWidget {
  final List<Snapshot> points;
  final Color? color;
  final List<ChartMark> marks;
  final ChartGoal? goal;
  final List<ChartLayer> layers;
  /// No casal: quanto o dinheiro precisaria valer em cada ponto só para acompanhar a inflação (aportes corrigidos).
  final List<double>? inflation;
  const EvolutionChart(this.points, {super.key, this.color, this.marks = const [], this.goal, this.layers = const [], this.inflation});

  @override
  State<EvolutionChart> createState() => _EvolutionChartState();
}

class _EvolutionChartState extends State<EvolutionChart> {
  int? _touched; // ponto sob o dedo (null: hoje)
  int? _period; // meses mostrados (null: tudo)

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final all = widget.points;
    if (all.length < 2) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text('O gráfico aparece a partir do segundo mês de aportes.', style: t.bodyMedium),
      );
    }

    // período mostrado
    final periods = <(int?, String)>[if (all.length > 6) (6, '6 meses'), if (all.length > 12) (12, '1 ano'), (null, 'Tudo')];
    final period = periods.any((p) => p.$1 == _period) ? _period : null;
    final start = period == null ? 0 : math.max(0, all.length - period);
    final pts = all.sublist(start);
    // só quem tem algum valor no período (uma faixa zerada cobriria a de baixo)
    final layers = [
      for (final l in widget.layers)
        if (l.points.length == all.length && l.points.skip(start).any((p) => p.gross.abs() >= 0.005))
          ChartLayer(l.name, l.color, l.points.sublist(start)),
    ];
    final stacked = layers.isNotEmpty;
    // linha da inflação: só no casal (no gráfico de uma pessoa, a linha tracejada já é o "Se sacar")
    final infl = stacked && widget.inflation?.length == all.length ? widget.inflation!.sublist(start) : null;
    final last = pts.length - 1;
    final today = all.last.date;

    // projeção no ritmo atual até o prazo da meta
    final goal = widget.goal;
    final ahead = goal == null ? 0 : math.max(0, monthsUntil(today, goal.deadline));
    final proj = goal == null || ahead == 0 ? const <({double invested, double total})>[] : project(pts.last.gross, goal.monthly, goal.rate, ahead);
    final maxX = last + math.max(0, proj.length - 1);
    final t0 = parseIso(today);
    String monthAt(int i) => i <= last ? pts[i].date : isoDate(DateTime.utc(t0.year, t0.month + (i - last), 1));

    final inv = widget.color ?? cs.primary, earn = Palette.gold(context), net = Palette.muted(context);
    final projColor = earn.withValues(alpha: 0.85);
    final inflColor = cs.onSurface.withValues(alpha: 0.62);
    double stackAt(int i, int upTo) => [for (var k = 0; k <= upTo; k++) layers[k].points[i].gross].fold(0.0, (a, b) => a + b);

    var maxY = 0.0;
    for (var i = 0; i <= last; i++) {
      maxY = math.max(maxY, stacked ? math.max(pts[i].gross, stackAt(i, layers.length - 1)) : pts[i].gross);
    }
    for (final p in proj) {
      maxY = math.max(maxY, p.total);
    }
    for (final v in infl ?? const <double>[]) {
      maxY = math.max(maxY, v);
    }
    if (goal != null && goal.level > 0) maxY = math.max(maxY, goal.level);
    if (maxY <= 0) maxY = 1;

    String axis(double v) {
      if (discreet.value) return '••••';
      if (v >= 1000) return '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1).replaceAll('.', ',').replaceAll(RegExp(r',0$'), '')} mil';
      return v.round().toString();
    }

    final label = t.labelSmall?.copyWith(color: muted);
    LinearGradient fade(Color c, double top, double bottom) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [c.withValues(alpha: top), c.withValues(alpha: bottom)],
    );
    const steps = LineChartStepData(stepDirection: LineChartStepData.stepDirectionBackward);
    FlDotData endDot(Color c) => FlDotData(
      checkToShowDot: (spot, _) => spot.x == last.toDouble(),
      getDotPainter: (_, _, _, _) => FlDotCirclePainter(radius: 4.5, color: c, strokeWidth: 2, strokeColor: Palette.card(context)),
    );
    List<FlSpot> spots(double Function(int i) f) => [for (var i = 0; i <= last; i++) FlSpot(i.toDouble(), f(i))];

    final mainColor = stacked ? layers.last.color : earn;
    final bars = <LineChartBarData>[
      if (!stacked) ...[
        LineChartBarData(
          spots: spots((i) => pts[i].gross),
          isStepLineChart: true,
          lineChartStepData: steps,
          color: earn,
          barWidth: 2.5,
          dotData: endDot(earn),
          belowBarData: BarAreaData(show: true, gradient: fade(earn, 0.30, 0.05)),
        ),
        LineChartBarData(
          spots: spots((i) => pts[i].invested),
          isStepLineChart: true,
          lineChartStepData: steps,
          color: inv,
          barWidth: 2,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(show: true, gradient: fade(inv, 0.55, 0.18)),
        ),
        LineChartBarData(
          spots: spots((i) => pts[i].net),
          isStepLineChart: true,
          lineChartStepData: steps,
          color: net,
          barWidth: 1.5,
          dashArray: const [5, 4],
          dotData: const FlDotData(show: false),
        ),
      ] else
        for (var k = 0; k < layers.length; k++)
          LineChartBarData(
            spots: spots((i) => stackAt(i, k)),
            isStepLineChart: true,
            lineChartStepData: steps,
            color: layers[k].color,
            barWidth: 2,
            dotData: k == layers.length - 1 ? endDot(layers[k].color) : const FlDotData(show: false),
            belowBarData: k == 0 ? BarAreaData(show: true, gradient: fade(layers[k].color, 0.42, 0.16)) : BarAreaData(show: false),
          ),
      if (proj.length > 1)
        LineChartBarData(
          spots: [for (var k = 0; k < proj.length; k++) FlSpot((last + k).toDouble(), proj[k].total)],
          color: projColor,
          barWidth: 2,
          dashArray: const [2, 4],
          dotData: FlDotData(
            checkToShowDot: (spot, _) => spot.x == maxX.toDouble(),
            getDotPainter: (_, _, _, _) => FlDotCirclePainter(radius: 4, color: Palette.card(context), strokeWidth: 2, strokeColor: earn),
          ),
        ),
      if (infl != null)
        LineChartBarData(
          spots: spots((i) => infl[i]),
          isStepLineChart: true,
          lineChartStepData: steps,
          color: inflColor,
          barWidth: 1.6,
          dashArray: const [5, 4],
          dotData: const FlDotData(show: false),
        ),
      // Cópias invisíveis das faixas de baixo, com o degrau do lado contrário: para pintar entre duas linhas,
      // o fl_chart percorre a de baixo de trás para frente, e sem isso o degrau cai no lugar errado.
      for (var k = 0; k < layers.length - 1; k++)
        LineChartBarData(
          show: false,
          spots: spots((i) => stackAt(i, k)),
          isStepLineChart: true,
          lineChartStepData: const LineChartStepData(stepDirection: LineChartStepData.stepDirectionForward),
        ),
    ];
    final firstCopy = bars.length - (layers.isEmpty ? 0 : layers.length - 1);

    // saques no dia certo (vários no mesmo mês viram uma marca só)
    final byMonth = <String, List<ChartMark>>{};
    for (final m in widget.marks) {
      (byMonth[m.date.substring(0, 7)] ??= []).add(m);
    }
    final groups = <(double, List<ChartMark>)>[
      for (final g in byMonth.values)
        if (chartX(pts, g.first.date) case final x?) (x, g),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    final step = math.max(1, (maxX / 5).ceil());
    final sel = (_touched ?? last).clamp(0, maxX).toInt();
    // folga em cima para o texto dos saques (duas linhas quando há mais de um)
    final topY = maxY * (groups.length > 1 ? 1.2 : 1.12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, pts, layers, proj, sel, last, monthAt, infl),
        if (periods.length > 1) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final (n, text) in periods)
              ChoiceChip(
                label: Text(text),
                visualDensity: VisualDensity.compact,
                selected: period == n,
                onSelected: (_) => setState(() {
                  _period = n;
                  _touched = null;
                }),
              ),
          ]),
        ],
        const SizedBox(height: 12),
        SizedBox(
          height: 210,
          child: LayoutBuilder(builder: (context, box) => LineChart(
            LineChartData(
              minX: 0,
              maxX: maxX.toDouble(),
              minY: 0,
              maxY: topY,
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1, dashArray: const [4, 4]),
              ),
              borderData: FlBorderData(show: false),
              extraLinesData: _extraLines(context, box, groups, maxX, goal, topY, earn),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: !discreet.value,
                    reservedSize: _axisW,
                    getTitlesWidget: (v, meta) =>
                        v == meta.max ? const SizedBox.shrink() : SideTitleWidget(meta: meta, child: Text(axis(v), style: label)),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    reservedSize: _bottomH,
                    getTitlesWidget: (v, meta) {
                      final i = v.round();
                      // um rótulo a cada [step] meses, sem encostar no último
                      if ((v - i).abs() > 0.01 || i < 0 || i > maxX || (i != maxX && (i % step != 0 || maxX - i < step))) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(monthShort(monthAt(i)), style: i > last ? label?.copyWith(fontStyle: FontStyle.italic) : label),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchCallback: (event, resp) {
                  final hit = resp?.lineBarSpots;
                  final next = !event.isInterestedForInteractions || hit == null || hit.isEmpty ? null : hit.first.x.round();
                  if (next != _touched) setState(() => _touched = next);
                },
                getTouchedSpotIndicator: (bar, idx) => idx.map((spotIdx) {
                  final isMain = bar.color == mainColor && bar.dashArray == null;
                  final isProj = bar.color == projColor && spotIdx > 0;
                  if (!isMain && !isProj) return const TouchedSpotIndicatorData(FlLine(color: Colors.transparent, strokeWidth: 0), FlDotData(show: false));
                  return TouchedSpotIndicatorData(
                    FlLine(color: cs.outline, strokeWidth: 1, dashArray: const [3, 3]),
                    FlDotData(
                      getDotPainter: (_, _, _, _) =>
                          FlDotCirclePainter(radius: 5, color: Palette.card(context), strokeWidth: 2.5, strokeColor: isMain ? mainColor : earn),
                    ),
                  );
                }).toList(),
                // sem caixa flutuante: o valor aparece fixo em cima do gráfico
                touchTooltipData: LineTouchTooltipData(getTooltipItems: (spots) => [for (final _ in spots) null]),
              ),
              lineBarsData: bars,
              // no casal, cada faixa pintada com a cor da pessoa
              betweenBarsData: [
                for (var k = 1; k < layers.length; k++)
                  BetweenBarsData(fromIndex: k, toIndex: firstCopy + k - 1, gradient: fade(layers[k].color, 0.42, 0.16)),
              ],
            ),
          )),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            if (!stacked) ...[
              ChartLegend(inv, 'Colocado do bolso'),
              ChartLegend(earn, 'Rendimento'),
              ChartLegend(net, 'Se sacar, recebe', dashed: true),
            ] else
              for (final l in layers) ChartLegend(l.color, l.name),
            if (goal != null && goal.level > 0) ChartLegend(earn, 'Meta', dashed: true),
            if (proj.length > 1) ChartLegend(projColor, 'No ritmo atual', dotted: true),
            if (infl != null) ChartLegend(inflColor, 'Aportes + inflação', dashed: true),
          ],
        ),
        if (goal != null && goal.level > 0) ...[
          const SizedBox(height: 10),
          Text(_goalText(goal, pts.last.gross, proj, ahead), style: t.bodySmall?.copyWith(color: muted)),
        ],
      ],
    );
  }

  /// Linhas por cima do gráfico: os saques e a meta. O nome da meta fica em cima da linha dela; quando a meta é o
  /// ponto mais alto e o nome encostaria no texto de um saque no topo, ele vai para baixo da linha.
  ExtraLinesData _extraLines(BuildContext context, BoxConstraints box, List<(double, List<ChartMark>)> groups, num maxX,
      ChartGoal? goal, double topY, Color color) {
    final boxes = <MarkLabelBox>[];
    final marks = _markLines(context, groups, maxX, box.maxWidth - (discreet.value ? 0 : _axisW), boxes);
    if (goal == null || goal.level <= 0) return ExtraLinesData(verticalLines: marks);
    final style = _labelStyle(context);
    final name = 'Meta · ${goal.name}';
    final size = _textSize(context, name, style);
    final lineTop = (box.maxHeight - _bottomH) * (1 - goal.level / topY);
    final below = goalLabelHitsMarks(lineTop, size.width, size.height, boxes);
    return ExtraLinesData(verticalLines: marks, horizontalLines: [
      HorizontalLine(
        y: goal.level,
        color: color,
        strokeWidth: 1.5,
        dashArray: const [6, 4],
        label: HorizontalLineLabel(
          show: true,
          alignment: below ? Alignment.bottomLeft : Alignment.topLeft,
          padding: below
              ? const EdgeInsets.only(left: _goalLabelLeft, top: _goalLabelGap)
              : const EdgeInsets.only(left: _goalLabelLeft, bottom: _goalLabelGap),
          style: style,
          labelResolver: (_) => name,
        ),
      ),
    ]);
  }

  /// Estilo dos textos das linhas por cima do gráfico (saques e meta).
  TextStyle? _labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w600);

  /// Tamanho de um texto, medido com o mesmo estilo com que o fl_chart desenha os textos das linhas.
  Size _textSize(BuildContext context, String s, TextStyle? style) {
    final measured = DefaultTextStyle.of(context).style.merge(const TextStyle(fontSize: 11).merge(style));
    return (TextPainter(text: TextSpan(text: s, style: measured), textDirection: TextDirection.ltr)..layout()).size;
  }

  /// Linhas dos saques. O texto vai para o lado com mais espaço, encurtado se não couber; se encostar no
  /// da marca anterior, desce uma linha; sem espaço nem embaixo, fica só a linha. [boxes] recebe onde cada texto ficou.
  List<VerticalLine> _markLines(
      BuildContext context, List<(double, List<ChartMark>)> groups, num maxX, double plotW, List<MarkLabelBox> boxes) {
    final style = _labelStyle(context);
    double width(String s) => _textSize(context, s, style).width;
    String fit(String s, double room) {
      if (width(s) <= room) return s;
      var n = s.length;
      while (n > 3 && width('${s.substring(0, n).trimRight()}…') > room) {
        n--;
      }
      return n <= 3 ? '' : '${s.substring(0, n).trimRight()}…';
    }

    const pad = 4.0, gap = 8.0;
    final rowEnd = [double.negativeInfinity, double.negativeInfinity]; // onde termina o último texto de cada linha
    final lines = <VerticalLine>[];
    for (final (x, group) in groups) {
      final px = maxX <= 0 ? 0.0 : x / maxX * plotW;
      final toRight = px <= plotW / 2;
      final more = group.length == 1 ? '' : ' (+${group.length - 1})';
      final head = fit(group.first.label, (toRight ? plotW - px : px) - pad - 2 - width(more));
      final text = head.isEmpty ? '' : '$head$more';
      final w = width(text);
      final from = toRight ? px + pad : px - pad - w;
      final row = text.isEmpty ? -1 : (rowEnd[0] + gap <= from ? 0 : (rowEnd[1] + gap <= from ? 1 : -1));
      if (row >= 0) {
        rowEnd[row] = from + w;
        boxes.add((row: row, from: from, to: from + w));
      }
      lines.add(VerticalLine(
        x: x,
        color: Palette.loss(context).withValues(alpha: 0.75),
        strokeWidth: 1.2,
        dashArray: const [3, 3],
        label: VerticalLineLabel(
          show: row >= 0,
          alignment: toRight ? Alignment.topRight : Alignment.topLeft,
          padding: EdgeInsets.only(left: pad, right: pad, top: row == 1 ? _markRowStep : 0),
          style: style,
          labelResolver: (_) => text,
        ),
      ));
    }
    return lines;
  }

  /// Resumo da meta embaixo do gráfico: quando chega no ritmo atual, ou quanto fica faltando no prazo.
  String _goalText(ChartGoal goal, double current, List<({double invested, double total})> proj, int ahead) {
    if (current >= goal.level) return 'O fundo já tem o que a meta ${goal.name} precisa.';
    final pace = goal.monthly > 0 ? ' (${money(goal.monthly)} por mês)' : '';
    if (ahead == 0) return 'O prazo da meta ${goal.name} é este mês.';
    final reach = monthsToReach(current, goal.level, goal.monthly, goal.rate);
    if (reach != null && reach <= ahead) {
      final t0 = parseIso(widget.points.last.date);
      final when = deadlineBr(isoDate(DateTime.utc(t0.year, t0.month + reach, 1)).substring(0, 7));
      final early = ahead - reach;
      return 'No ritmo atual$pace, chega na meta em $when${early > 0 ? ', ${early == 1 ? '1 mês' : '$early meses'} antes do prazo' : ', bem no prazo'}.';
    }
    return 'No ritmo atual$pace, em ${deadlineBr(goal.deadline)} o fundo chega a ${moneyShort(proj.last.total)}; a meta pede ${moneyShort(goal.level)}.';
  }

  /// Valor fixo em cima do gráfico: o mês sob o dedo (ou hoje) e o que ele tinha.
  Widget _header(
    BuildContext context,
    List<Snapshot> pts,
    List<ChartLayer> layers,
    List<({double invested, double total})> proj,
    int i,
    int last,
    String Function(int) monthAt,
    List<double>? infl,
  ) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final String title, value;
    final List<(String, String, Color?)> stats;
    if (i > last) {
      final k = i - last, p = proj[k], goal = widget.goal!;
      title = '${monthName(monthAt(i))} de ${monthAt(i).substring(0, 4)} · no ritmo atual';
      value = money(p.total);
      stats = [('Aportes até lá', money(goal.monthly * k), null), ('Rendimento até lá', money(p.total - p.invested), null), ('Meta', money(goal.level), null)];
    } else {
      final p = pts[i];
      title = i == last ? 'Hoje, ${dateBr(p.date)}' : 'Fim de ${monthName(p.date)} de ${p.date.substring(0, 4)}';
      value = money(p.gross);
      stats = layers.isEmpty
          ? [('Colocado', money(p.invested), null), ('Rendeu', money(p.earnings), null), ('Se sacar', money(p.net), null)]
          : [
              for (final l in layers) (l.name, money(l.points[i].gross), l.color),
              ('Rendeu', money(p.earnings), null),
              // acima (ou abaixo) da linha da inflação, desde o começo, antes do imposto
              if (infl != null) ('Ganho real', money(p.gross - infl[i]), null),
            ];
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: t.labelMedium?.copyWith(color: muted)),
      const SizedBox(height: 2),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: numStyle(t.headlineSmall))),
      const SizedBox(height: 6),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (name, v, color) in stats)
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (color != null) ...[
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  const SizedBox(width: 4),
                ],
                Flexible(child: Text(name, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: muted))),
              ]),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: numStyle(t.labelLarge))),
            ]),
          ),
      ]),
    ]);
  }
}

class ChartLegend extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed, dotted;
  const ChartLegend(this.color, this.label, {super.key, this.dashed = false, this.dotted = false});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (dotted)
        Row(children: [
          for (var k = 0; k < 3; k++) Container(width: 3, height: 3, margin: const EdgeInsets.only(right: 2), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        ])
      else
        Container(
          width: dashed ? 14 : 10,
          height: dashed ? 2 : 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(dashed ? 1 : 99)),
        ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Palette.muted(context))),
    ],
  );
}
