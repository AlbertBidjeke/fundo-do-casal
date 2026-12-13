import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../state.dart';
import '../theme.dart';

/// Escolha da Selic das projeções: a de hoje ou a que o mercado espera (Boletim Focus). Só aparece depois que o
/// celular conseguiu buscar o Focus uma vez.
class RateChoice extends StatelessWidget {
  final AppState s;
  const RateChoice(this.s, {super.key});

  static String _pct(double monthly) => '${((math.pow(1 + monthly, 12) - 1) * 100).toStringAsFixed(1).replaceAll('.', ',')}%';

  @override
  Widget build(BuildContext context) {
    final focus = s.focusMonthlyRate;
    if (focus == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final f = s.focus!;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Selic:', style: t.bodyMedium),
          ChoiceChip(
            label: Text('Hoje · ${_pct(s.todayMonthlyRate)}'),
            selected: !s.useFocus,
            onSelected: (_) => s.setUseFocus(false),
          ),
          ChoiceChip(
            label: Text('Focus · ${_pct(focus)}'),
            selected: s.useFocus,
            onSelected: (_) => s.setUseFocus(true),
          ),
        ]),
        if (s.useFocus)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Média da Selic que o mercado espera nos próximos 2 anos (Boletim Focus de ${dateBr(f.date)}).',
              style: t.bodySmall?.copyWith(color: Palette.muted(context)),
            ),
          ),
      ]),
    );
  }
}
