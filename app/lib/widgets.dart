import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import 'calc.dart';
import 'format.dart';
import 'help.dart';
import 'model.dart';

/// Número grande com rótulo e "?" opcional.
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
        Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(label, style: t.labelLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          if (topic != null) HelpButton(topic!, example: example),
        ]),
        Text(value, style: (big ? t.headlineMedium : t.titleLarge)?.copyWith(fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}

class SectionCard extends StatelessWidget {
  final String? title;
  final Widget child;
  final Widget? trailing;
  const SectionCard({super.key, this.title, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null)
            Row(children: [
              Expanded(child: Text(title!, style: Theme.of(context).textTheme.titleMedium)),
              ?trailing,
            ]),
          if (title != null) const SizedBox(height: 12),
          child,
        ]),
      ),
    );
  }
}

/// Resumo: quanto colocou, quanto vale hoje, quanto rendeu e se sacar hoje.
class SummaryGrid extends StatelessWidget {
  final Snapshot s;
  const SummaryGrid(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final good = Theme.of(context).colorScheme.primary;
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Stat('Quanto vale hoje', money(s.gross), big: true, topic: Topic.valeHojeVsLiquido)),
      ]),
      const SizedBox(height: 12),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Stat('Colocado do bolso', money(s.invested))),
        Expanded(
          child: Stat('Quanto rendeu', '${money(s.earnings)}  ${discreet.value ? '' : pct(s.earningsPct, sign: true)}',
              color: s.earnings >= 0 ? good : Colors.red, topic: Topic.rendeu),
        ),
      ]),
      const SizedBox(height: 12),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Stat('Se sacar hoje, recebe', money(s.net), topic: Topic.imposto,
              example: discreet.value ? null : 'Imposto estimado se sacar tudo hoje: ${money(s.tax)}.'),
        ),
      ]),
    ]);
  }
}

/// Evolução patrimonial: área de baixo = colocado do bolso; área de cima = rendimento; linha tracejada = líquido.
class EvolutionChart extends StatelessWidget {
  final List<Snapshot> points;
  const EvolutionChart(this.points, {super.key});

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
    final inv = cs.primary, earn = cs.tertiary, net = cs.onSurface;
    final maxY = points.map((p) => p.gross).reduce(math.max);
    final step = math.max(1, (points.length / 5).ceil());
    FlSpot spot(int i, double v) => FlSpot(i.toDouble(), v);

    return Column(children: [
      SizedBox(
        height: 220,
        child: LineChart(
          LineChartData(
            minY: 0,
            maxY: maxY * 1.1,
            gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant, strokeWidth: 0.5)),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: !discreet.value,
                  reservedSize: 64,
                  getTitlesWidget: (v, meta) => v == meta.max
                      ? const SizedBox.shrink()
                      : SideTitleWidget(meta: meta, child: Text(moneyShort(v), style: t.labelSmall)),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 1,
                  reservedSize: 28,
                  getTitlesWidget: (v, meta) {
                    final i = v.round();
                    if ((v - i).abs() > 0.01 || i < 0 || i >= points.length || (i % step != 0 && i != points.length - 1)) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(meta: meta, child: Text(monthShort(points[i].date), style: t.labelSmall));
                  },
                ),
              ),
            ),
            lineTouchData: LineTouchData(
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
                  return LineTooltipItem(txt, TextStyle(color: cs.onInverseSurface, fontSize: 12), textAlign: TextAlign.left);
                }).toList(),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [for (var i = 0; i < points.length; i++) spot(i, points[i].gross)],
                color: earn,
                barWidth: 2,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: true, color: earn.withValues(alpha: 0.30)),
              ),
              LineChartBarData(
                spots: [for (var i = 0; i < points.length; i++) spot(i, points[i].invested)],
                color: inv,
                barWidth: 2,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: true, color: inv.withValues(alpha: 0.45)),
              ),
              LineChartBarData(
                spots: [for (var i = 0; i < points.length; i++) spot(i, points[i].net)],
                color: net,
                barWidth: 1.5,
                dashArray: const [6, 4],
                dotData: const FlDotData(show: false),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 16, runSpacing: 4, children: [
        _Legend(inv, 'Colocado do bolso'),
        _Legend(earn, 'Rendimento'),
        _Legend(net, 'Se sacar, recebe', dashed: true),
      ]),
    ]);
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;
  const _Legend(this.color, this.label, {this.dashed = false});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 14,
          height: dashed ? 2 : 10,
          decoration: BoxDecoration(color: color.withValues(alpha: dashed ? 1 : 0.6), borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ]);
}

/// Lista de aportes com status estimado/confirmado.
class MovementTile extends StatelessWidget {
  final Movement m;
  final String? who;
  final VoidCallback? onTap;
  const MovementTile(this.m, {super.key, this.who, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, label, color) = switch (m.type) {
      MoveType.aporte => (Icons.arrow_downward, 'Aporte', cs.primary),
      MoveType.saque => (Icons.arrow_upward, 'Saque', cs.error),
      MoveType.pulo => (Icons.pause_circle_outline, 'Este mês não deu', cs.onSurfaceVariant),
    };
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, color: color, size: 20)),
      title: Text(m.type == MoveType.pulo ? label : '$label ${money(m.amount)}'),
      subtitle: Text([dateBr(m.date), ?who, if (m.type != MoveType.pulo) (m.confirmed ? 'confirmado' : 'estimado')].join(' · ')),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
    );
  }
}

class StreakChip extends StatelessWidget {
  final int months;
  final String label;
  const StreakChip(this.months, this.label, {super.key});
  @override
  Widget build(BuildContext context) => ActionChip(
        avatar: const Icon(Icons.local_fire_department, size: 18),
        label: Text(months == 1 ? '1 mês seguido $label' : '$months meses seguidos $label'),
        onPressed: () => showHelp(context, Topic.sequencia),
      );
}
