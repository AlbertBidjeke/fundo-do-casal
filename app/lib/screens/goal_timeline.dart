import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../fund_split.dart' show addMonths;
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'rate_choice.dart';

/// Uma meta na linha do tempo: em quantos meses chega (0 = já chegou; null = mais de 50 anos).
class TimelineStop {
  final Goal goal;
  final int? months;
  final bool done;
  const TimelineStop(this.goal, this.months, this.done);
}

/// As metas na ordem em que chegam, no ritmo dos últimos 3 meses e com a divisão do fundo de vocês.
List<TimelineStop> timelineStops(AppState s) {
  final d = s.data!;
  final f = s.paceForecast;
  final stops = [
    for (final g in d.goals)
      if (s.goalCurrent(g) >= s.goalTargetBrl(g) - 0.005) TimelineStop(g, 0, true) else TimelineStop(g, f[g.id], false),
  ];
  stops.sort((a, b) {
    if (a.done != b.done) return a.done ? -1 : 1;
    final x = a.months ?? 1 << 30, y = b.months ?? 1 << 30;
    return x != y ? x.compareTo(y) : a.goal.id.compareTo(b.goal.id);
  });
  return stops;
}

/// Linha do tempo das metas: quando cada uma chega, no ritmo de agora, e se isso fica antes ou depois do prazo.
class GoalTimelineCard extends StatelessWidget {
  final AppState s;
  const GoalTimelineCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final pace = s.recentMonthly.values.fold(0.0, (a, b) => a + b);
    final stops = timelineStops(s);
    return SectionCard(
      title: 'Linha do tempo',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          pace <= 0
              ? 'Sem aportes nos últimos 3 meses: com os próximos aportes, aparece aqui quando cada meta chega.'
              : 'Quando cada meta chega no ritmo dos últimos 3 meses${discreet.value ? '' : ' (${money(pace)} por mês)'}, '
                  'com a divisão do fundo de vocês:',
          style: t.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: 8),
        RateChoice(s),
        const SizedBox(height: 4),
        for (var i = 0; i < stops.length; i++) _StopRow(stops[i], d.today.substring(0, 7), last: i == stops.length - 1),
      ]),
    );
  }
}

class _StopRow extends StatelessWidget {
  final TimelineStop stop;
  final String month; // AAAA-MM de hoje
  final bool last;
  const _StopRow(this.stop, this.month, {required this.last});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final g = stop.goal;
    final n = stop.months;
    final arrival = n == null ? null : addMonths(month, n);
    // o que comparar com a chegada: o mês da ida (viagem com data) ou o prazo
    final due = g.tripDate?.substring(0, 7) ?? g.deadline;
    final late = arrival != null && due != null && !stop.done ? monthsUntil('$due-01', arrival) : null;
    final paused = g.pausedIn(month);
    final (Color color, String note) = stop.done
        ? (Palette.gain(context), 'já chegou')
        : arrival == null
        ? (Palette.loss(context), 'no ritmo de agora, mais de 50 anos')
        : paused
        ? (muted, 'pausada até ${deadlineBr(addMonths(g.pause!.until, -1))}${late != null && late > 0 ? ' · ${_months(late)} depois do prazo' : ''}')
        : due == null
        ? (Palette.gold(context), 'sem prazo')
        : late! > 0
        ? (Palette.warn(context), '${_months(late)} depois ${g.tripDate != null ? 'da ida' : 'do prazo'} (${deadlineBr(due)})')
        : (Palette.gain(context), late == 0 ? 'no mês ${g.tripDate != null ? 'da ida' : 'do prazo'}' : '${_months(-late)} antes ${g.tripDate != null ? 'da ida' : 'do prazo'}');
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 64,
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              stop.done ? 'já' : arrival == null ? '—' : deadlineBr(arrival),
              style: numStyle(t.labelMedium, weight: FontWeight.w600),
            ),
          ),
        ),
        // trilho: bolinha de cada meta ligada à próxima
        SizedBox(
          width: 20,
          child: Column(children: [
            const SizedBox(height: 3),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Palette.card(context), width: 2)),
            ),
            if (!last) Expanded(child: Container(width: 2, color: Palette.soft(context))),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(g.name, style: t.titleSmall),
              Text(note, style: t.bodySmall?.copyWith(color: muted)),
            ]),
          ),
        ),
      ]),
    );
  }

  static String _months(int n) => n == 1 ? '1 mês' : '$n meses';
}
