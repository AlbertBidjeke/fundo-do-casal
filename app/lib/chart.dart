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

/// Parte do dinheiro (uma das pessoas, ou o fundo e os outros investimentos), com um ponto para cada ponto do gráfico.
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

/// Valor curto para caber em cima de uma coluna: R$ 403, 1,2 mil.
String chartMoney(double v) => v >= 1000
    ? '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1).replaceAll('.', ',').replaceAll(RegExp(r',0$'), '')} mil'
    : 'R\$ ${v.round()}';

/// Resumo da meta embaixo do gráfico: quando chega no ritmo atual, ou quanto fica faltando no prazo.
String goalPaceText(ChartGoal goal, Snapshot today, List<({double invested, double total})> proj, int ahead) {
  final current = today.gross;
  if (current >= goal.level) return 'O fundo já tem o que a meta ${goal.name} precisa.';
  final pace = goal.monthly > 0 ? ' (${money(goal.monthly)} por mês)' : '';
  if (ahead == 0) return 'O prazo da meta ${goal.name} é este mês.';
  final reach = monthsToReach(current, goal.level, goal.monthly, goal.rate);
  if (reach != null && reach <= ahead) {
    final t0 = parseIso(today.date);
    final when = deadlineBr(isoDate(DateTime.utc(t0.year, t0.month + reach, 1)).substring(0, 7));
    final early = ahead - reach;
    return 'No ritmo atual$pace, chega na meta em $when${early > 0 ? ', ${early == 1 ? '1 mês' : '$early meses'} antes do prazo' : ', bem no prazo'}.';
  }
  return 'No ritmo atual$pace, em ${deadlineBr(goal.deadline)} o fundo chega a ${moneyShort(proj.last.total)}; a meta pede ${moneyShort(goal.level)}.';
}

/// A cor da coluna: de baixo para cima, a de cada parte ocupa o tamanho dela, e uma passa suavemente para a outra.
LinearGradient trailGradient(List<(Color, double)> amounts, Color fallback) {
  final sum = amounts.fold(0.0, (a, p) => a + math.max(0.0, p.$2));
  final parts = sum <= 0 ? const <(Color, double)>[] : [for (final (c, v) in amounts) if (v / sum >= 0.005) (c, v / sum)];
  if (parts.length < 2) {
    final c = parts.isEmpty ? (amounts.isEmpty ? fallback : amounts.first.$1) : parts.first.$1;
    return LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [c, Color.lerp(c, Colors.white, 0.22)!]);
  }
  final colors = [parts.first.$1], stops = [0.0];
  var at = 0.0;
  for (var k = 0; k + 1 < parts.length; k++) {
    at += parts[k].$2;
    // a passagem fica em volta da divisão, sem invadir quem tem pouco
    final half = math.min(0.25, math.min(parts[k].$2, parts[k + 1].$2) / (parts.length > 2 ? 2 : 1));
    colors.addAll([parts[k].$1, parts[k + 1].$1]);
    stops.addAll([math.max(0.0, at - half), math.min(1.0, at + half)]);
  }
  return LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [...colors, parts.last.$1], stops: [...stops, 1.0]);
}

/// A coluna de uma pessoa ou de um investimento: a cor vai do tom escuro ao claro, e a ponta é a parte que rendeu.
LinearGradient soloGradient(Color base, Color earn, double earned) {
  final deep = Color.lerp(base, Colors.black, 0.28)!, light = Color.lerp(base, Colors.white, 0.18)!;
  if (earned < 0.00005) return LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [deep, light]);
  // o rendimento do começo é fino demais para aparecer: a ponta tem pelo menos 5% da coluna
  final tip = earned.clamp(0.05, 1.0), half = math.min(0.25, math.min(tip, 1 - tip));
  return LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [deep, light, earn, earn], stops: [0, 1 - tip - half, 1 - tip + half, 1]);
}

/// De quem é a trilha: muda a cor das colunas e os quadros embaixo dela.
enum TrailKind {
  /// O fundo de uma pessoa ou um investimento: colocado, rendeu e quanto sai se sacar.
  single,
  /// O fundo do casal: o dinheiro dos dois numa coluna só.
  couple,
  /// O fundo e os outros investimentos.
  together,
}

/// Evolução patrimonial: uma trilha de 12 meses, contados do primeiro aporte, que vai enchendo mês a mês. Quando o
/// dinheiro tem partes ([layers]: as duas pessoas, ou o fundo e os outros investimentos), a cor de uma passa para a da
/// outra na altura da parte de cada uma naquele mês; sem partes, a ponta da coluna tem a cor do rendimento.
/// Depois de um ano começa outra trilha, e as antigas continuam nos botões.
class EvolutionChart extends StatefulWidget {
  final List<Snapshot> points; // um por mês, o último é hoje
  final TrailKind kind;
  final Color? color;
  final List<ChartLayer> layers;
  final List<ChartMark> marks;
  final ChartGoal? goal;
  /// Do casal: quanto o dinheiro precisaria valer em cada mês só para acompanhar a inflação. A diferença é o "Ganho real".
  final List<double>? inflation;
  const EvolutionChart(this.points, {super.key, this.kind = TrailKind.single, this.color, this.layers = const [], this.marks = const [], this.goal, this.inflation});

  @override
  State<EvolutionChart> createState() => _EvolutionChartState();
}

class _EvolutionChartState extends State<EvolutionChart> {
  static const _size = 12;
  int? _touched; // mês sob o dedo, contado do primeiro aporte (null: o último da trilha)
  int? _year; // trilha mostrada (null: a de agora)

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context), loss = Palette.loss(context);
    final pts = widget.points;
    if (pts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text('O gráfico aparece depois do primeiro aporte.', style: t.bodyMedium),
      );
    }
    final last = pts.length - 1;
    final years = last ~/ _size + 1;
    final year = math.min(_year ?? years - 1, years - 1);
    final start = year * _size;
    final end = math.min(last, start + _size - 1); // último mês desta trilha que já existe
    final t0 = parseIso(pts.first.date);
    String monthAt(int i) => isoDate(DateTime.utc(t0.year, t0.month + i, 1));

    // projeção no ritmo atual até o prazo da meta
    final goal = widget.goal != null && widget.goal!.level > 0 ? widget.goal : null;
    final ahead = goal == null ? 0 : math.max(0, monthsUntil(pts.last.date, goal.deadline));
    final proj = goal == null || ahead == 0 ? const <({double invested, double total})>[] : project(pts.last.gross, goal.monthly, goal.rate, ahead);
    final reach = math.min(start + _size - 1, last + math.max<int>(0, proj.length - 1)); // último mês com valor, contando a projeção
    double total(int i) => i <= last ? pts[i].gross : proj[i - last].total;
    // um investimento que vale menos do que foi colocado: o pedaço que falta aparece em cima da coluna
    double missing(int i) => widget.kind == TrailKind.single && i <= last ? math.max(0.0, pts[i].invested - pts[i].gross) : 0;
    final lost = [for (var i = start; i <= end; i++) missing(i)].any((v) => v >= 0.005);

    // o alto da trilha: a meta, quando o prazo cai nela; sem meta, sobra espaço no começo do ano para o dinheiro crescer
    final due = goal != null && last + ahead >= start && last + ahead < start + _size;
    var top = 0.0;
    for (var i = start; i <= reach; i++) {
      top = math.max(top, total(i) + missing(i));
    }
    if (due) {
      top = math.max(top, goal.level);
    } else if (reach == end) {
      top /= 0.5 + 0.5 * (end - start + 1) / _size;
    }
    if (top <= 0) top = 1;
    // com o prazo mais longe, a linha também aparece se o ritmo atual já chega nela nesta trilha
    final goalHere = goal != null && (due || (year == years - 1 && goal.level <= top));

    final sel = (_touched ?? end).clamp(start, reach).toInt();
    final withdrawn = <String, String>{};
    for (final m in widget.marks) {
      withdrawn.update(m.date.substring(0, 7), (v) => v.split('\n').contains(m.label) ? v : '$v\n${m.label}', ifAbsent: () => m.label);
    }
    String? withdrawal(int i) => i <= last ? withdrawn[monthAt(i).substring(0, 7)] : null;
    final anyWithdrawal = [for (var i = start; i <= end; i++) withdrawal(i)].nonNulls.isNotEmpty;
    final base = widget.color ?? cs.primary;
    // quem escolheu o dourado como a sua cor vê o rendimento em verde
    final golden = personColors['dourado']!;
    final earn = base == golden.light || base == golden.dark ? Palette.gain(context) : Palette.gold(context);
    final blend = widget.layers.isEmpty ? base : Color.lerp(widget.layers.first.color, widget.layers.last.color, 0.5)!;
    LinearGradient gradient(int i) => widget.layers.isEmpty
        ? soloGradient(base, earn, pts[i].gross <= 0 ? 0 : pts[i].earnings / pts[i].gross)
        : trailGradient([for (final l in widget.layers) (l.color, l.points[i].gross)], base);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ..._header(context, sel, last, proj, monthAt, end - start + 1, last > end),
      if (years > 1) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (var y = 0; y < years; y++)
            ChoiceChip(
              label: Text('${y + 1}º ano'),
              visualDensity: VisualDensity.compact,
              selected: y == year,
              onSelected: (_) => setState(() {
                _year = y;
                _touched = null;
              }),
            ),
        ]),
      ],
      const SizedBox(height: 10),
      _trail(context, start, end, last, reach, sel, top, goalHere ? goal.level : null, total, missing, monthAt, withdrawal, gradient, blend),
      if (withdrawal(sel) != null) ...[
        const SizedBox(height: 6),
        Text(withdrawal(sel)!, style: t.labelSmall?.copyWith(color: loss)),
      ],
      const SizedBox(height: 14),
      _boxes(context, sel, last, proj, base, earn),
      if (goalHere || reach > end || lost || anyWithdrawal) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 16, runSpacing: 6, children: [
          if (lost) ChartLegend(loss.withValues(alpha: 0.4), 'Abaixo do colocado'),
          if (anyWithdrawal) ChartLegend(loss, widget.marks.every((m) => m.label == 'Resgate') ? 'Mês com resgate' : 'Mês com saque'),
          if (goalHere) ChartLegend(cs.onSurface.withValues(alpha: 0.7), 'Meta · ${goal.name}', dashed: true),
          if (reach > end) ChartLegend(blend.withValues(alpha: 0.4), 'No ritmo atual'),
        ]),
      ],
      if (goal != null) ...[
        const SizedBox(height: 10),
        Text(goalPaceText(goal, pts.last, proj, ahead), style: t.bodySmall?.copyWith(color: muted)),
      ],
    ]);
  }

  /// O mês escolhido (ou hoje), o valor dos dois junto e quanto mudou desde o mês anterior.
  List<Widget> _header(BuildContext context, int i, int last, List<({double invested, double total})> proj, String Function(int) monthAt, int filled, bool complete) {
    final t = Theme.of(context).textTheme;
    final pts = widget.points;
    final muted = Palette.muted(context);
    final month = monthAt(i);
    final title = i > last
        ? '${monthName(month)} de ${month.substring(0, 4)} · no ritmo atual'
        : (i == last ? 'Hoje, ${dateBr(pts[i].date)}' : 'Fim de ${monthName(month)} de ${month.substring(0, 4)}');
    final change = i > 0 && i <= last ? pts[i].gross - pts[i - 1].gross : null;
    final up = (change ?? 0) >= 0;
    final color = up ? Palette.gain(context) : Palette.loss(context);
    final gold = Palette.gold(context);
    return [
      Row(children: [
        Expanded(flex: 3, child: Text(title, style: t.labelMedium?.copyWith(color: muted))),
        const SizedBox(width: 8),
        // com a letra do celular muito grande, o texto encolhe em vez de sair do cartão
        Expanded(
          flex: 2,
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              // o ano já terminou: o selo fica dourado
              decoration: BoxDecoration(color: complete ? gold.withValues(alpha: 0.18) : Palette.soft(context), borderRadius: BorderRadius.circular(99)),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (complete) ...[Icon(Icons.workspace_premium, size: 14, color: gold), const SizedBox(width: 4)],
                  Text('$filled de 12 meses', style: numStyle(t.labelSmall, color: complete ? Theme.of(context).colorScheme.onSurface : muted)),
                ]),
              ),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 2),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(money(i > last ? proj[i - last].total : pts[i].gross), style: numStyle(t.headlineLarge)),
      ),
      if (change != null && change.abs() >= 0.005)
        Row(children: [
          Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 16, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text('${money(change.abs())} a ${up ? 'mais' : 'menos'} que em ${monthName(monthAt(i - 1))}', style: numStyle(t.bodySmall, weight: FontWeight.w600, color: color)),
          ),
        ]),
    ];
  }

  Widget _trail(BuildContext context, int start, int end, int last, int reach, int sel, double top, double? goalLevel, double Function(int) total, double Function(int) missing,
      String Function(int) monthAt, String? Function(int) withdrawal, LinearGradient Function(int) gradient, Color blend) {
    const plotH = 168.0, labelH = 24.0, topH = 28.0; // em cima, lugar para a etiqueta do valor
    final cs = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.labelSmall;
    final muted = Palette.muted(context), loss = Palette.loss(context);
    final dark = cs.brightness == Brightness.dark;
    double height(double v) => v < 0.005 ? 0 : math.max(4.0, (v / top).clamp(0.0, 1.0) * plotH);
    return LayoutBuilder(builder: (context, box) {
      final slot = box.maxWidth / _size;
      final barW = math.min(30.0, slot * 0.72);
      void pick(double dx) {
        final i = (start + (dx / slot).floor()).clamp(start, reach); // meses vazios: fica no último com valor
        if (i != sel) setState(() => _touched = i);
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => pick(d.localPosition.dx),
        onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
        child: TweenAnimationBuilder<double>(
          key: ValueKey('trilha-$start'), // outro ano: as colunas enchem de novo
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 900),
          builder: (context, v, _) {
            // uma coluna depois da outra, da esquerda para a direita
            double grow(int k) => Curves.easeOutCubic.transform(((v - 0.4 * k / _size) / 0.6).clamp(0.0, 1.0));
            return SizedBox(
              height: plotH + labelH + topH,
              child: Stack(children: [
                for (var k = 0; k < _size; k++)
                  Positioned(
                    left: slot * (k + 0.5) - barW / 2,
                    bottom: labelH,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(barW / 2),
                      child: Container(
                        width: barW,
                        height: plotH,
                        color: cs.onSurface.withValues(alpha: dark ? 0.09 : 0.055),
                        alignment: Alignment.bottomCenter,
                        child: start + k > reach
                            ? null
                            : AnimatedOpacity(
                                duration: const Duration(milliseconds: 180),
                                opacity: _touched == null || start + k == sel ? 1 : 0.5,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(barW / 2),
                                  child: SizedBox(
                                    key: ValueKey('mes-${start + k}'),
                                    width: barW,
                                    height: height(total(start + k)) * grow(k),
                                    child: start + k > last
                                        ? CustomPaint(painter: ChartStripes(blend))
                                        : DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: gradient(start + k),
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                for (var k = 0; k < _size; k++)
                  if (v == 1 && start + k <= last && missing(start + k) >= 0.005)
                    Positioned(
                      left: slot * (k + 0.5) - barW / 2,
                      bottom: labelH + height(total(start + k)),
                      child: Container(
                        key: ValueKey('falta-${start + k}'),
                        width: barW,
                        height: math.max(4.0, (missing(start + k) / top) * plotH),
                        decoration: BoxDecoration(color: loss.withValues(alpha: 0.14), border: Border.all(color: loss.withValues(alpha: 0.7)), borderRadius: BorderRadius.circular(barW / 3)),
                      ),
                    ),
                if (goalLevel != null) ...[
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: labelH + height(goalLevel) - 1,
                    child: Row(children: [
                      for (var k = 0; k < 40; k++)
                        Expanded(child: Container(height: 1.5, margin: const EdgeInsets.only(right: 3), color: cs.onSurface.withValues(alpha: 0.7))),
                    ]),
                  ),
                  Positioned(
                    right: 0,
                    bottom: labelH + height(goalLevel) - 10,
                    child: Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(color: cs.inverseSurface, shape: BoxShape.circle),
                      child: Icon(Icons.flag_rounded, size: 12, color: cs.onInverseSurface),
                    ),
                  ),
                ],
                // o valor do mês escolhido, em cima da coluna dele
                if (!discreet.value && total(sel) >= 0.005)
                  Positioned(
                    left: (slot * (sel - start + 0.5) - 40).clamp(0.0, math.max(0.0, box.maxWidth - 80)).toDouble(),
                    width: 80,
                    bottom: labelH + height(total(sel) + missing(sel)) * grow(sel - start) + 5,
                    child: Align(
                      alignment: Alignment((((slot * (sel - start + 0.5)) - (slot * (sel - start + 0.5) - 40).clamp(0.0, math.max(0.0, box.maxWidth - 80))) / 40 - 1).clamp(-1.0, 1.0).toDouble(), 0),
                      child: Opacity(
                        opacity: grow(sel - start),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: cs.inverseSurface, borderRadius: BorderRadius.circular(99)),
                          child: Text(chartMoney(total(sel)), maxLines: 1, style: numStyle(small, weight: FontWeight.w700, color: cs.onInverseSurface)),
                        ),
                      ),
                    ),
                  ),
                for (var k = 0; k < _size; k++) ...[
                  Positioned(
                    left: slot * k,
                    width: slot,
                    bottom: 0,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        monthShort(monthAt(start + k)).split('/').first,
                        style: small?.copyWith(letterSpacing: 0, color: start + k == sel ? cs.onSurface : muted, fontWeight: start + k == sel ? FontWeight.w700 : null),
                      ),
                    ),
                  ),
                  if (start + k <= last && withdrawal(start + k) != null)
                    Positioned(
                      left: slot * (k + 0.5) - 4,
                      bottom: labelH - 4,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: loss, shape: BoxShape.circle, border: Border.all(color: Palette.card(context), width: 1)),
                      ),
                    ),
                ],
              ]),
            );
          },
        ),
      );
    });
  }

  /// Embaixo da trilha, em quadros: de onde vem o valor do mês escolhido.
  Widget _boxes(BuildContext context, int i, int last, List<({double invested, double total})> proj, Color base, Color earn) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final soft = Palette.soft(context), earnBox = earn.withValues(alpha: 0.14), baseBox = base.withValues(alpha: 0.12);
    final List<(String, double, Color)> stats;
    if (i > last) {
      final k = i - last, p = proj[k], goal = widget.goal!;
      stats = [('Aportes até lá', goal.monthly * k, soft), ('Rendimento até lá', p.total - p.invested, earnBox), ('Meta', goal.level, soft)];
    } else {
      final p = widget.points[i];
      final infl = widget.inflation?.length == widget.points.length ? widget.inflation : null;
      stats = switch (widget.kind) {
        TrailKind.single => [('Colocado', p.invested, baseBox), ('Rendeu', p.earnings, earnBox), ('Se sacar', p.net, soft)],
        TrailKind.couple => [
            ('Colocado', p.invested, baseBox),
            ('Rendeu', p.earnings, earnBox),
            // enquanto não sai um IPCA que corrija algum aporte, seria o mesmo número do "Rendeu": não aparece
            if (infl != null && money(p.gross - infl[i]) != money(p.earnings)) ('Ganho real', p.gross - infl[i], soft),
          ],
        TrailKind.together => [for (final l in widget.layers) (l.name, l.points[i].gross, l.color.withValues(alpha: 0.14)), ('Rendeu', p.earnings, soft)],
      };
    }
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (k, (name, v, color)) in stats.indexed) ...[
          if (k > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: muted, letterSpacing: 0)),
                const SizedBox(height: 2),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(money(v), style: numStyle(t.labelLarge))),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Coluna de um mês da projeção: listras inclinadas sobre um fundo claro, para não parecer dinheiro que já existe.
class ChartStripes extends CustomPainter {
  final Color color;
  const ChartStripes(this.color);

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
  bool shouldRepaint(ChartStripes old) => old.color != color;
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
