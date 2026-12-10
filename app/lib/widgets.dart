import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import 'calc.dart';
import 'format.dart';
import 'help.dart';
import 'model.dart';
import 'theme.dart';

/// Número com rótulo e "?" opcional.
class Stat extends StatelessWidget {
  final String label, value;
  final Topic? topic;
  final String? example;
  final Color? color;
  final bool big;
  const Stat(this.label, this.value, {super.key, this.topic, this.example, this.color, this.big = false});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(label, style: t.labelLarge?.copyWith(color: Palette.muted(context))),
            ),
            if (topic != null) HelpButton(topic!, example: example),
          ],
        ),
        Text(value, style: numStyle(big ? t.headlineMedium : t.titleLarge, color: color)),
      ],
    );
  }
}

/// Cartão branco arredondado com título opcional.
class SectionCard extends StatelessWidget {
  final String? title;
  final Widget child;
  final Widget? trailing;
  const SectionCard({super.key, this.title, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                SizedBox(
                  height: 40,
                  child: Row(
                    children: [
                      Expanded(child: Text(title!, style: Theme.of(context).textTheme.titleMedium)),
                      ?trailing,
                    ],
                  ),
                ),
              if (title != null) const SizedBox(height: 8),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Etiqueta arredondada (ex.: "+4,0%", "No ritmo").
class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final Color? background;
  final IconData? icon;
  const Pill(this.text, {super.key, required this.color, this.background, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: background ?? color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 15, color: color), const SizedBox(width: 4)],
        Text(text, style: numStyle(Theme.of(context).textTheme.labelMedium, color: color)),
      ],
    ),
  );
}

/// Bolinha com a inicial da pessoa, na cor dela.
class PersonAvatar extends StatelessWidget {
  final String name;
  final Color color;
  final double size;
  const PersonAvatar(this.name, this.color, {super.key, this.size = 36});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: Text(
      name.isEmpty ? '?' : name[0].toUpperCase(),
      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.42),
    ),
  );
}

/// Quadro de dica com ícone (ex.: quanto falta por mês para a meta).
class InfoBox extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;

  /// Botão opcional abaixo do texto.
  final Widget? action;
  const InfoBox(this.icon, this.text, {super.key, this.color, this.action});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35)),
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cartão de destaque no topo das telas: quanto vale hoje, quanto rendeu e quanto entra se sacar.
class HeroCard extends StatelessWidget {
  final Snapshot s;
  final List<Color> gradient;
  final String title;
  final Widget? extra;
  const HeroCard(this.s, {super.key, required this.gradient, required this.title, this.extra});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const white = Colors.white;
    final soft = white.withValues(alpha: 0.72);
    final up = s.earnings >= 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: gradient.last.withValues(alpha: 0.28), blurRadius: 24, offset: const Offset(0, 10))],
        ),
        child: Stack(
          children: [
            // círculos decorativos
            Positioned(right: -40, top: -50, child: _Circle(170, white.withValues(alpha: 0.07))),
            Positioned(right: 50, bottom: -70, child: _Circle(140, white.withValues(alpha: 0.05))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(title, style: t.labelLarge?.copyWith(color: soft, letterSpacing: 0.3)),
                      ),
                      HelpButton(Topic.valeHojeVsLiquido, color: soft),
                    ],
                  ),
                  Text('Quanto vale hoje', style: t.bodySmall?.copyWith(color: soft)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      money(s.gross),
                      style: numStyle(t.displaySmall, weight: FontWeight.w800, color: white),
                    ),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => showHelp(context, Topic.rendeu),
                    child: Pill(
                      discreet.value ? 'Rendeu R\$ ••••' : 'Rendeu ${money(s.earnings)} · ${pct(s.earningsPct, sign: true)}',
                      icon: up ? Icons.trending_up : Icons.trending_down,
                      color: white,
                      background: white.withValues(alpha: 0.16),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(height: 1, color: white.withValues(alpha: 0.15)),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _HeroStat('Colocado do bolso', money(s.invested))),
                      Expanded(
                        child: _HeroStat(
                          'Se sacar hoje',
                          money(s.net),
                          onHelp: () => showHelp(
                            context,
                            Topic.imposto,
                            example: discreet.value ? null : 'Imposto estimado se sacar tudo hoje: ${money(s.tax)}.',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (extra != null) ...[const SizedBox(height: 14), extra!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label, value;
  final VoidCallback? onHelp;
  const _HeroStat(this.label, this.value, {this.onHelp});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final soft = Colors.white.withValues(alpha: 0.72);
    return InkWell(
      onTap: onHelp,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: t.bodySmall?.copyWith(color: soft)),
              if (onHelp != null) ...[const SizedBox(width: 4), Icon(Icons.help_outline, size: 14, color: soft)],
            ],
          ),
          const SizedBox(height: 2),
          Text(value, style: numStyle(t.titleMedium, color: Colors.white)),
        ],
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  final double size;
  final Color color;
  const _Circle(this.size, this.color);
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

/// Evolução patrimonial: área de baixo = colocado do bolso; área de cima = rendimento; linha tracejada = líquido.
class EvolutionChart extends StatelessWidget {
  final List<Snapshot> points;
  final Color? color;
  const EvolutionChart(this.points, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    if (points.length < 2) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text('O gráfico aparece a partir do segundo mês de aportes.', style: t.bodyMedium),
      );
    }
    final inv = color ?? cs.primary, earn = Palette.gold(context), net = Palette.muted(context);
    // eixo curto: "1,5 mil", "500"
    String axis(double v) {
      if (discreet.value) return '••••';
      if (v >= 1000) return '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1).replaceAll('.', ',').replaceAll(RegExp(r',0$'), '')} mil';
      return v.round().toString();
    }

    final maxY = points.map((p) => p.gross).reduce(math.max);
    final step = math.max(1, (points.length / 5).ceil());
    final label = t.labelSmall?.copyWith(color: Palette.muted(context));
    List<FlSpot> spots(double Function(Snapshot) f) => [for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), f(points[i]))];
    LinearGradient fade(Color c, double top, double bottom) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        c.withValues(alpha: top),
        c.withValues(alpha: bottom),
      ],
    );

    return Column(
      children: [
        SizedBox(
          height: 210,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: maxY * 1.12,
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1, dashArray: const [4, 4]),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: !discreet.value,
                    reservedSize: 48,
                    getTitlesWidget: (v, meta) => v == meta.max
                        ? const SizedBox.shrink()
                        : SideTitleWidget(
                            meta: meta,
                            child: Text(axis(v), style: label),
                          ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    reservedSize: 28,
                    getTitlesWidget: (v, meta) {
                      final i = v.round();
                      final last = points.length - 1;
                      // um rótulo a cada [step] meses, sem encostar no último
                      if ((v - i).abs() > 0.01 || i < 0 || i > last || (i != last && (i % step != 0 || last - i < step))) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(monthShort(points[i].date), style: label),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                getTouchedSpotIndicator: (bar, idx) => idx
                    .map(
                      (_) => TouchedSpotIndicatorData(
                        FlLine(color: cs.outline, strokeWidth: 1, dashArray: const [3, 3]),
                        FlDotData(
                          getDotPainter: (_, _, _, _) =>
                              FlDotCirclePainter(radius: 4, color: Palette.card(context), strokeWidth: 2.5, strokeColor: earn),
                        ),
                      ),
                    )
                    .toList(),
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => cs.inverseSurface,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItems: (spots) => spots.map((s) {
                    if (s.barIndex != 0) return null;
                    final p = points[s.x.round()];
                    final txt = discreet.value
                        ? monthShort(p.date)
                        : '${monthShort(p.date)}\nColocado: ${money(p.invested)}\nRendeu: ${money(p.earnings)}\nImposto: ${money(p.tax)}\nLíquido: ${money(p.net)}';
                    return LineTooltipItem(txt, TextStyle(color: cs.onInverseSurface, fontSize: 12, height: 1.4), textAlign: TextAlign.left);
                  }).toList(),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots((p) => p.gross),
                  isCurved: true,
                  preventCurveOverShooting: true,
                  color: earn,
                  barWidth: 2.5,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(show: true, gradient: fade(earn, 0.30, 0.05)),
                ),
                LineChartBarData(
                  spots: spots((p) => p.invested),
                  isCurved: true,
                  preventCurveOverShooting: true,
                  color: inv,
                  barWidth: 2,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(show: true, gradient: fade(inv, 0.55, 0.18)),
                ),
                LineChartBarData(
                  spots: spots((p) => p.net),
                  isCurved: true,
                  preventCurveOverShooting: true,
                  color: net,
                  barWidth: 1.5,
                  dashArray: const [5, 4],
                  dotData: const FlDotData(show: false),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [_Legend(inv, 'Colocado do bolso'), _Legend(earn, 'Rendimento'), _Legend(net, 'Se sacar, recebe', dashed: true)],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;
  const _Legend(this.color, this.label, {this.dashed = false});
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
      Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Palette.muted(context))),
    ],
  );
}

/// Linha de registro: aporte, saque ou mês sem aporte.
class MovementTile extends StatelessWidget {
  final Movement m;
  final String? who;
  final Color? whoColor;
  final VoidCallback? onTap;
  const MovementTile(this.m, {super.key, this.who, this.whoColor, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (icon, label, color, sign) = switch (m.type) {
      MoveType.aporte => (Icons.south_west, 'Aporte', Palette.gain(context), '+ '),
      MoveType.saque => (Icons.north_east, 'Saque', Palette.loss(context), '− '),
      MoveType.pulo => (Icons.pause, 'Este mês não deu', Palette.muted(context), ''),
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (who != null) ...[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: whoColor ?? Palette.muted(context), shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 5),
                        Text('$who · ', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                      ],
                      Text(
                        dateBr(m.date),
                        style: numStyle(t.bodySmall, weight: FontWeight.w400, color: Palette.muted(context)),
                      ),
                      if (m.type != MoveType.pulo)
                        Text(m.confirmed ? ' · confirmado' : ' · estimado', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                    ],
                  ),
                ],
              ),
            ),
            if (m.type != MoveType.pulo) Text('$sign${money(m.amount)}', style: numStyle(t.bodyLarge, color: color)),
            if (onTap != null) Icon(Icons.chevron_right, color: Palette.muted(context), size: 20),
          ],
        ),
      ),
    );
  }
}

/// "8 meses seguidos": toca e explica.
class StreakChip extends StatelessWidget {
  final int months;
  final String label;
  const StreakChip(this.months, this.label, {super.key});
  @override
  Widget build(BuildContext context) {
    final gold = Palette.gold(context);
    final text = months == 1 ? '1 mês seguido $label' : '$months meses seguidos $label';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Material(
        color: gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => showHelp(context, Topic.sequencia),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.local_fire_department, color: gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(text.trim(), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                ),
                Icon(Icons.chevron_right, color: gold),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
