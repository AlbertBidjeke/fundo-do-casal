import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../fund_split.dart' show addMonths;
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Pausar uma meta: por quanto tempo, o que acontece até ela voltar e, se ela tem prazo, adiar o prazo junto.
/// Devolve true se pausou.
Future<bool?> showGoalPause(BuildContext context, AppState s, Goal g) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _GoalPause(s, g));

class _GoalPause extends StatefulWidget {
  final AppState s;
  final Goal g;
  const _GoalPause(this.s, this.g);
  @override
  State<_GoalPause> createState() => _GoalPauseState();
}

class _GoalPauseState extends State<_GoalPause> {
  int _months = 3;
  bool _postpone = false;
  bool _busy = false;
  String? _error;

  /// Com o prazo de antes ou o adiado: quanto ela vai pedir por mês quando voltar (0: nada, ou sem prazo).
  double _needAfter(String back, String? deadline) {
    final s = widget.s, g = widget.g;
    final current = s.goalCurrent(g), target = s.goalTargetBrl(g);
    if (deadline == null || current >= target) return 0;
    final left = math.max(1, monthsUntil('$back-01', deadline) + 1);
    return monthlyContribution(current, target, left, s.monthlyRate);
  }

  Future<void> _save() async {
    final s = widget.s, g = widget.g;
    final back = addMonths(s.data!.today.substring(0, 7), _months);
    final cents = (s.goalFund(g) * 100).round(); // a parte do fundo de hoje fica com ela durante a pausa
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await s.run((api) => api.pauseGoal(g.id, until: back, cents: cents, postpone: _postpone ? _months : 0));
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, g = widget.g, d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final back = addMonths(d.today.substring(0, 7), _months);
    // viagem com data marcada: a data da ida não muda com a pausa
    final canPostpone = g.deadline != null && g.tripDate == null;
    final moved = canPostpone ? addMonths(g.deadline!, _months) : null;
    final deadline = _postpone && moved != null ? moved : g.deadline;
    final need = _needAfter(back, deadline);
    final split = g.isCouple && d.people.length > 1;
    final part = s.goalFund(g);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Pausar ${g.name}', style: t.headlineSmall),
              const SizedBox(height: 8),
              Text(
                'Até voltar, ela fica com o que já tem${part > 0 && !discreet.value ? ' (${money(part)} do fundo)' : ''}, sai do combinado do mês '
                'e não aparece como atrasada. O dinheiro novo vai para as outras metas. Quando ela volta, a divisão do fundo volta a ser a de antes.',
                style: t.bodyMedium?.copyWith(color: muted),
              ),
              const SizedBox(height: 16),
              Text('Por quanto tempo', style: t.labelLarge),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final n in const [1, 2, 3, 6, 12])
                  ChoiceChip(label: Text(n == 1 ? '1 mês' : '$n meses'), selected: _months == n, onSelected: (_) => setState(() => _months = n)),
              ]),
              const SizedBox(height: 8),
              Text('Ela volta em ${monthName('$back-01')} de ${back.substring(0, 4)}.', style: t.bodyMedium),
              if (canPostpone)
                SwitchListTile(
                  value: _postpone,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Adiar o prazo junto'),
                  subtitle: Text('De ${deadlineBr(g.deadline!)} para ${deadlineBr(moved!)}'),
                  onChanged: (v) => setState(() => _postpone = v),
                ),
              if (deadline != null && need > 0) ...[
                const SizedBox(height: 8),
                InfoBox(
                  Icons.lightbulb_outline,
                  'Quando voltar: ${money(need)} por mês até ${deadlineBr(deadline)}${split ? ', ou ${money(need / 2)} para cada um' : ''}.',
                  color: Palette.gold(context),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.pause), label: const Text('Pausar')),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
    );
  }
}
