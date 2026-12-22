import 'dart:math' as math;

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

/// Evolução patrimonial: uma coluna por mês e, em cima, o valor do mês tocado (ou de hoje). A coluna é dividida entre
/// as faixas de [layers] (o casal, ou o fundo e os outros investimentos); sem elas, entre o que foi colocado e o que
/// rendeu. Opcional: saques marcados e a meta com a projeção no ritmo atual.
class EvolutionChart extends StatefulWidget {
  final List<Snapshot> points;
  final Color? color;
  final List<ChartMark> marks;
  final ChartGoal? goal;
  final List<ChartLayer> layers;
  /// No casal: quanto o dinheiro precisaria valer em cada ponto só para acompanhar a inflação (aportes corrigidos).
  /// A diferença para o valor do fundo é o "Ganho real" em cima do gráfico.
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
    if (all.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text('O gráfico aparece depois do primeiro aporte.', style: t.bodyMedium),
      );
    }

    // período mostrado
    final periods = <(int?, String)>[if (all.length > 6) (6, '6 meses'), if (all.length > 12) (12, '1 ano'), (null, 'Tudo')];
    final period = periods.any((p) => p.$1 == _period) ? _period : null;
    final start = period == null ? 0 : math.max(0, all.length - period);
    final pts = all.sublist(start);
    // de uma pessoa (ou de um investimento): o que foi colocado embaixo, o que rendeu em cima
    final single = widget.layers.isEmpty;
    final inv = widget.color ?? cs.primary;
    // quem escolheu o dourado como a sua cor vê o rendimento em verde, para as duas faixas não se confundirem
    final golden = personColors['dourado']!;
    final earn = inv == golden.light || inv == golden.dark ? Palette.gain(context) : Palette.gold(context);
    final source = single
        ? [
            ChartLayer('Colocado', inv, [for (final p in all) Snapshot(p.date, 0, math.min(p.invested, p.gross), 0)]),
            ChartLayer('Rendeu', earn, [for (final p in all) Snapshot(p.date, 0, math.max(0.0, p.earnings), 0)]),
          ]
        : widget.layers;
    // só as faixas com algum valor no período
    final layers = [
      for (final l in source)
        if (l.points.length == all.length && l.points.skip(start).any((p) => p.gross.abs() >= 0.005))
          ChartLayer(l.name, l.color, l.points.sublist(start)),
    ];
    final infl = !single && widget.inflation?.length == all.length ? widget.inflation!.sublist(start) : null;
    final last = pts.length - 1;
    final today = all.last.date;

    // projeção no ritmo atual até o prazo da meta
    final goal = widget.goal;
    final ahead = goal == null ? 0 : math.max(0, monthsUntil(today, goal.deadline));
    final proj = goal == null || ahead == 0 ? const <({double invested, double total})>[] : project(pts.last.gross, goal.monthly, goal.rate, ahead);
    final maxX = last + math.max<int>(0, proj.length - 1);
    final t0 = parseIso(today);
    String monthAt(int i) => i <= last ? pts[i].date : isoDate(DateTime.utc(t0.year, t0.month + (i - last), 1));

    var maxY = 0.0;
    for (final p in pts) {
      maxY = math.max(maxY, single ? math.max(p.gross, p.invested) : p.gross);
    }
    for (final p in proj) {
      maxY = math.max(maxY, p.total);
    }
    if (goal != null && goal.level > 0) maxY = math.max(maxY, goal.level);
    if (maxY <= 0) maxY = 1;

    final sel = (_touched ?? last).clamp(0, maxX).toInt();
    final header = [
      _header(context, pts, single ? source : layers, single, proj, sel, last, monthAt, infl),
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
    ];
    final goalNote = [
      if (goal != null && goal.level > 0) ...[
        const SizedBox(height: 10),
        Text(_goalText(goal, pts.last.gross, proj, ahead), style: t.bodySmall?.copyWith(color: muted)),
      ],
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...header,
      const SizedBox(height: 12),
      _columns(context, pts, layers, single, proj, sel, last, maxX, maxY, monthAt),
      ...goalNote,
    ]);
  }

  /// Uma coluna por mês, dividida entre as faixas; os meses da projeção vêm claros, só com o contorno. O valor fica
  /// em cima da coluna (com muitos meses, só no alto do gráfico). Um investimento que vale menos do que foi colocado
  /// ganha, em cima, o pedaço que falta. Toque ou arraste para ver o mês.
  Widget _columns(BuildContext context, List<Snapshot> pts, List<ChartLayer> layers, bool single, List<({double invested, double total})> proj,
      int sel, int last, int maxX, double maxY, String Function(int) monthAt) {
    const plotH = 168.0, labelH = 22.0, topH = 30.0; // em cima, lugar para a etiqueta do valor
    final cs = Theme.of(context).colorScheme;
    final muted = Palette.muted(context), loss = Palette.loss(context);
    // de uma pessoa, o dourado já é o rendimento: a projeção usa a cor dela
    final ahead = single ? widget.color ?? cs.primary : Palette.gold(context);
    final goalColor = cs.onSurface.withValues(alpha: 0.7);
    final small = Theme.of(context).textTheme.labelSmall;
    final goal = widget.goal;
    final n = maxX + 1;
    final withdrawn = <String, String>{};
    for (final m in widget.marks) {
      withdrawn.update(m.date.substring(0, 7), (v) => v.split('\n').contains(m.label) ? v : '$v\n${m.label}', ifAbsent: () => m.label);
    }
    // quanto falta para voltar ao que foi colocado
    double missing(int i) => single && i <= last ? math.max(0.0, pts[i].invested - pts[i].gross) : 0;
    final lost = [for (var i = 0; i <= last; i++) missing(i)].any((v) => v >= 0.005);
    double height(double v) => (v / maxY).clamp(0.0, 1.0) * plotH;
    double total(int i) => i <= last ? pts[i].gross : proj[i - last].total;
    String short(double v) => v >= 1000
        ? '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1).replaceAll('.', ',').replaceAll(RegExp(r',0$'), '')} mil'
        : 'R\$ ${v.round()}';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, box) {
        final slot = box.maxWidth / n;
        final barW = math.max(2.0, math.min(48.0, slot * 0.64));
        final step = math.max(1, (46 / slot).ceil()); // um mês escrito a cada [step], mais o escolhido, sem encostar um no outro
        void pick(double dx) {
          final i = (dx / slot).floor().clamp(0, maxX);
          if (i != sel) setState(() => _touched = i);
        }
        final radius = Radius.circular(math.min(10, barW / 2.6));
        // a cor um pouco mais clara em cima, para a coluna ter volume
        LinearGradient shade(Color c) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(c, Colors.white, 0.22)!, c],
            );

        Widget column(int i, double h) {
          final shape = BorderRadius.vertical(top: radius, bottom: const Radius.circular(3));
          if (i > last) {
            return ClipRRect(borderRadius: shape, child: CustomPaint(size: Size(barW, h), painter: _Stripes(ahead)));
          }
          final parts = [for (final (k, l) in layers.indexed) if (l.points[i].gross >= 0.005) (k, l.color, l.points[i].gross)];
          final gap = h > 14 ? 2.0 : 0.0;
          final room = math.max(0.0, h - gap * (parts.length - 1)), sum = parts.fold(0.0, (a, p) => a + p.$3);
          // uma faixa muito fina (o rendimento do começo) fica com 3 px, tirados da maior, para dar para ver
          final sizes = [for (final p in parts) math.max(math.min(3.0, room / parts.length), room * p.$3 / sum)];
          if (sizes.isNotEmpty) {
            sizes[sizes.indexOf(sizes.reduce(math.max))] -= sizes.fold(0.0, (a, b) => a + b) - room;
          }
          return ClipRRect(
            borderRadius: shape,
            child: SizedBox(
              width: barW,
              height: h,
              child: Column(verticalDirection: VerticalDirection.up, children: [
                for (final (n, (k, c, _)) in parts.indexed) ...[
                  if (n > 0) SizedBox(height: gap),
                  Container(key: ValueKey('faixa-$i-$k'), width: barW, height: sizes[n], decoration: BoxDecoration(gradient: shade(c))),
                ],
              ]),
            ),
          );
        }

        // centro da coluna, sem deixar o texto sair do cartão
        Widget centered(int i, double bottom, Widget child) {
          const w = 72.0;
          final left = (slot * (i + 0.5) - w / 2).clamp(0.0, math.max(0.0, box.maxWidth - w)).toDouble();
          final c = slot * (i + 0.5) - left; // onde está o centro da coluna dentro da caixa
          final align = c < w / 2 - 0.5 ? Alignment.centerLeft : (c > w / 2 + 0.5 ? Alignment.centerRight : Alignment.center);
          return Positioned(left: left, bottom: bottom, width: w, child: Align(alignment: align, child: child));
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => pick(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
          child: TweenAnimationBuilder<double>(
            key: ValueKey('$n-${pts.first.date}'), // outro período: as colunas crescem de novo
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 800),
            builder: (context, v, _) {
              // uma coluna depois da outra, da esquerda para a direita
              double grow(int i) => Curves.easeOutCubic.transform(((v - 0.4 * i / n) / 0.6).clamp(0.0, 1.0));
              return SizedBox(
                height: plotH + labelH + topH,
                child: Stack(children: [
                  // o mês escolhido (ou hoje) fica numa faixa clara
                  if (n > 1)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      left: slot * sel + math.min(2, slot * 0.05),
                      width: slot - 2 * math.min(2, slot * 0.05),
                      top: 0,
                      bottom: 0,
                      child: Container(decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: 0.055), borderRadius: BorderRadius.circular(math.min(12, slot / 3)))),
                    ),
                  for (var i = 0; i < n; i++)
                    Positioned(
                      left: slot * (i + 0.5) - barW / 2,
                      bottom: labelH + 1,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 180),
                        opacity: _touched == null || i == sel ? 1 : 0.5,
                        child: column(i, height(total(i)) * grow(i)),
                      ),
                    ),
                  for (var i = 0; i <= last; i++)
                    if (v == 1 && height(missing(i)) >= 1)
                      Positioned(
                        left: slot * (i + 0.5) - barW / 2,
                        bottom: labelH + 1 + height(total(i)),
                        child: Container(
                          width: barW,
                          height: height(missing(i)),
                          decoration: BoxDecoration(color: loss.withValues(alpha: 0.12), border: Border.all(color: loss.withValues(alpha: 0.7))),
                        ),
                      ),
                  if (goal != null && goal.level > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: labelH + height(goal.level),
                      child: Row(children: [
                        for (var k = 0; k < 40; k++)
                          Expanded(child: Container(height: 1.5, margin: const EdgeInsets.only(right: 3), color: goalColor)),
                      ]),
                    ),
                  if (goal != null && goal.level > 0)
                    Positioned(
                      left: 0,
                      bottom: labelH + height(goal.level) - 9,
                      child: Container(
                        width: 19,
                        height: 19,
                        decoration: BoxDecoration(color: cs.inverseSurface, shape: BoxShape.circle),
                        child: Icon(Icons.flag_rounded, size: 12, color: cs.onInverseSurface),
                      ),
                    ),
                  // com colunas estreitas, o valor fica só em cima do gráfico
                  if (!discreet.value && slot >= 52)
                    for (var i = 0; i < n; i++)
                      if (total(i) > 0)
                        centered(
                          i,
                          labelH + height(total(i) + missing(i)) * grow(i) + 5,
                          Opacity(
                            opacity: grow(i),
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: i == sel ? 7 : 3, vertical: i == sel ? 2 : 0),
                              decoration: BoxDecoration(
                                color: i == sel ? cs.inverseSurface : Palette.card(context), // a linha da meta não risca o número
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(short(total(i)),
                                  style: numStyle(small, weight: i == sel ? FontWeight.w700 : FontWeight.w500, color: i == sel ? cs.onInverseSurface : muted)),
                            ),
                          ),
                        ),
                  for (var i = 0; i < n; i++)
                    if (i == sel || ((i == maxX || (i % step == 0 && maxX - i >= step)) && (i - sel).abs() >= step))
                      centered(
                        i,
                        0,
                        Text(monthShort(monthAt(i)),
                            style: small?.copyWith(color: i == sel ? cs.onSurface : muted, fontWeight: i == sel ? FontWeight.w700 : null, fontStyle: i > last ? FontStyle.italic : null)),
                      ),
                  for (var i = 0; i <= last; i++)
                    if (withdrawn.containsKey(pts[i].date.substring(0, 7)))
                      Positioned(left: slot * (i + 0.5) - 3, bottom: labelH - 3, child: Container(width: 6, height: 6, decoration: BoxDecoration(color: loss, shape: BoxShape.circle))),
                ]),
              );
            },
          ),
        );
      }),
      if (sel <= last && withdrawn[pts[sel].date.substring(0, 7)] != null) ...[
        const SizedBox(height: 6),
        Text(withdrawn[pts[sel].date.substring(0, 7)]!, style: small?.copyWith(color: loss)),
      ],
      const SizedBox(height: 10),
      Wrap(spacing: 16, runSpacing: 6, children: [
        // as cores das faixas já estão no quadro de cima, menos nos meses da projeção
        if (sel > last) for (final l in layers) ChartLegend(l.color, l.name),
        if (lost) ChartLegend(loss.withValues(alpha: 0.4), 'Abaixo do colocado'),
        if (withdrawn.keys.any((m) => pts.any((p) => p.date.startsWith(m)))) ChartLegend(loss, widget.marks.every((m) => m.label == 'Resgate') ? 'Mês com resgate' : 'Mês com saque'),
        if (goal != null && goal.level > 0) ChartLegend(goalColor, 'Meta · ${goal.name}', dashed: true),
        if (proj.length > 1) ChartLegend(ahead.withValues(alpha: 0.4), 'No ritmo atual'),
      ]),
    ]);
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
    bool single,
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
      stats = single
          ? [
              ('Colocado', money(p.invested), layers[0].color),
              ('Rendeu', money(p.earnings), layers[1].color),
              ('Se sacar', money(p.net), null),
            ]
          : [
              for (final l in layers) (l.name, money(l.points[i].gross), l.color),
              ('Rendeu', money(p.earnings), null),
              // acima (ou abaixo) da inflação, desde o começo, antes do imposto. Enquanto não sai um IPCA que corrija
              // algum aporte, seria o mesmo número do "Rendeu": não aparece
              if (infl != null && money(p.gross - infl[i]) != money(p.earnings)) ('Ganho real', money(p.gross - infl[i]), null),
            ];
    }
    // quanto o total mudou desde o fim do mês anterior: aportes, saques e rendimento
    final change = i > 0 && i <= last ? pts[i].gross - pts[i - 1].gross : null;
    final changeColor = (change ?? 0) >= 0 ? Palette.gain(context) : Palette.loss(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: t.labelMedium?.copyWith(color: muted)),
      const SizedBox(height: 2),
      Row(children: [
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: numStyle(t.headlineMedium)))),
        if (change != null && change.abs() >= 0.005) ...[
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(6, 3, 9, 3),
            decoration: BoxDecoration(color: changeColor.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(99)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(change > 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 14, color: changeColor),
              const SizedBox(width: 2),
              Text('${money(change.abs())} no mês', style: numStyle(t.labelSmall, color: changeColor)),
            ]),
          ),
        ],
      ]),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (name, v, color) in stats)
            Expanded(child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (color != null) ...[
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                    const SizedBox(width: 4),
                  ],
                  Flexible(child: Text(name, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: muted))),
                ]),
                const SizedBox(height: 2),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: numStyle(t.labelLarge))),
              ]),
            )),
        ]),
      ),
    ]);
  }
}

/// Coluna de um mês da projeção: listras inclinadas sobre um fundo claro, para não parecer dinheiro que já existe.
class _Stripes extends CustomPainter {
  final Color color;
  const _Stripes(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = color.withValues(alpha: 0.13));
    final line = Paint()
      ..color = color.withValues(alpha: 0.38)
      ..strokeWidth = 1.6;
    // contadas a partir da base, para as listras não andarem enquanto a coluna cresce
    for (var y = size.height + size.width; y > 0; y -= 6) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - size.width), line);
    }
  }

  @override
  bool shouldRepaint(_Stripes old) => old.color != color;
}

class ChartLegend extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;
  const ChartLegend(this.color, this.label, {super.key, this.dashed = false});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: dashed ? 14 : 10,
        height: dashed ? 2 : 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(dashed ? 1 : 99)),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Palette.muted(context))),
      ),
    ],
  );
}
