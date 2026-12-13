// Cartão da semana do Copom na aba Metas: quando a Selic é decidida, o que o mercado espera (Focus) e quanto uma
// queda de 0,5 ponto atrasa a meta mais próxima. Ajuda o casal a decidir o aporte.

import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../focus.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

const _weekdays = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];

/// A meta que o cartão usa: a viagem ou meta do casal com o prazo mais perto que ainda não chegou.
Goal? copomGoal(AppState s) {
  final d = s.data!;
  final month = d.today.substring(0, 7);
  final list = d.goals
      .where((g) =>
          g.deadline != null && g.deadline != noDeadline && g.deadline!.compareTo(month) > 0 && !g.pausedIn(month) && s.goalCurrent(g) < s.goalTargetBrl(g))
      .toList()
    ..sort((a, b) {
      if (a.isCouple != b.isCouple) return a.isCouple ? -1 : 1;
      return a.deadline!.compareTo(b.deadline!);
    });
  return list.firstOrNull;
}

class CopomCard extends StatelessWidget {
  final AppState s;
  const CopomCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final week = copomThisWeek(d.today);
    final g = copomGoal(s);
    if (week == null || g == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final day = DateTime.parse(week.decision);
    final when = week.decision == d.today ? 'hoje, no começo da noite' : 'na ${_weekdays[day.weekday - 1]}, ${dateBr(week.decision).substring(0, 5)}';
    // o que o mercado espera: a Selic dessa reunião no Focus, comparada com a da reunião anterior
    final f = s.focus;
    final expected = f?.byMeeting[week.code];
    final prev = previousMeeting(week.code);
    final before = prev == null ? null : f?.byMeeting[prev];
    String? market;
    if (expected != null) {
      final diff = before == null ? null : expected - before;
      final pts = diff == null ? '' : diff.abs() < 0.01 ? ' (sem mudança)' : ' (${diff < 0 ? 'queda' : 'alta'} de ${_points(diff.abs())})';
      market = 'O mercado espera a Selic em ${_pctBr(expected)}$pts, pelo Boletim Focus.';
    }
    final pace = s.recentMonthly.values.fold(0.0, (a, b) => a + b);
    final left = monthsUntil(d.today, g.deadline!);
    final e = selicCutEffect(base: s.goalFund(g), monthly: pace, months: left, monthlyRate: s.monthlyRate);
    final days = e.days.round();
    final effect = pace <= 0
        ? null
        : days < 1
        ? 'Se a Selic cair 0,5 ponto, quase nada muda para ${g.name}: menos de 1 dia de atraso.'
        : 'Se a Selic cair 0,5 ponto, ${g.name} chega uns $days ${days == 1 ? 'dia' : 'dias'} depois'
            '${discreet.value ? '.' : '. Dá para compensar com ${money(e.less)} a mais até ${deadlineBr(g.deadline!)}.'}';
    return SectionCard(
      title: 'Semana do Copom',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('O Banco Central decide a Selic $when.', style: t.bodyLarge),
        if (market != null) ...[const SizedBox(height: 6), Text(market, style: t.bodyMedium?.copyWith(color: muted))],
        if (effect != null) ...[const SizedBox(height: 10), InfoBox(Icons.event_note, effect)],
      ]),
    );
  }

  /// 13,75 · 13,5 · 14 (sem zeros sobrando depois da vírgula).
  static String _num(double v) => v.toStringAsFixed(2).replaceAll('.', ',').replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r',$'), '');
  static String _pctBr(double v) => '${_num(v)}%';
  static String _points(double v) => '${_num(v)} ponto${v > 1 ? 's' : ''}';
}
