// "Por que rendeu isso?": a conta do rendimento do mês com os números do casal, sem jargão.

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../milestones.dart';
import '../model.dart';
import '../state.dart';
import '../summary.dart';
import '../theme.dart';
import '../why_earned.dart';

Future<void> showWhyEarned(BuildContext context, AppState s, String ym) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _WhyEarnedSheet(s, ym));

/// 0,000551 → "0,0551%".
String _pctDay(double v) => '${(v * 100).toStringAsFixed(4).replaceAll('.', ',')}%';

class _WhyEarnedSheet extends StatelessWidget {
  final AppState s;
  final String ym;
  const _WhyEarnedSheet(this.s, this.ym);

  String _label(EarnedPart p) {
    final days = p.days == 1 ? '1 dia útil' : '${p.days} dias úteis';
    if (p.date == null) return 'O que já estava no fundo, ${money(p.amount)}, rendendo $days';
    final day = dateBr(p.date!).substring(0, 5);
    if (p.type == MoveType.saque) {
      return p.days == 0 ? 'Saque de ${money(p.amount)} em $day: ainda não fez diferença' : 'Saque de ${money(p.amount)} em $day: deixou de render $days';
    }
    return p.days == 0 ? 'Aporte de ${money(p.amount)} em $day: ainda não rendeu' : 'Aporte de ${money(p.amount)} em $day, rendendo $days';
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data!, selic = s.selic!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final r = monthSummary(s, ym);
    final w = whyEarned(
      selic: selic,
      moves: d.movements,
      startDate: monthEnd(shiftMonth(ym, -1), d.today),
      endDate: monthEnd(ym, d.today),
      startValue: r.start.gross,
      total: r.earnings,
    );
    final partial = ym == d.today.substring(0, 7);
    final name = monthName('$ym-01');
    // parte do rendimento que iria para o imposto, pelo dinheiro que ainda está no fundo (o que já foi sacado não entra)
    final taxShare = r.end.unrealized > 0 ? (r.end.tax / r.end.unrealized).clamp(0.0, 1.0) : 0.0;
    String signed(double v) => '${v < 0 ? '− ' : '+ '}${money(v.abs())}';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Por que rendeu ${money(r.earnings)}?', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text('${cap(name)}${partial ? ' até hoje' : ''}, com os números de vocês.', style: t.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: 12),
          _Step(
            Icons.calendar_month_outlined,
            w.businessDays == 1 ? '1 dia útil' : '${w.businessDays} dias úteis',
            '${cap(name)} teve ${w.businessDays} ${w.businessDays == 1 ? 'dia útil' : 'dias úteis'}${partial ? ' até agora' : ''}. '
                'O Tesouro Reserva só rende em dia útil: fim de semana e feriado o dinheiro fica parado.',
          ),
          _Step(
            Icons.trending_up,
            '${_pctDay(w.dailyRate)} por dia útil',
            'Em cada dia útil, o dinheiro cresceu em média ${_pctDay(w.dailyRate)}: ${money(w.dailyRate * 1000, always: true)} a cada R\$ 1.000. '
                'Essa é a Selic, a taxa do Banco Central: dá uns ${pct(w.yearlyRate)} ao ano.',
          ),
          _Step(
            Icons.calculate_outlined,
            'A conta',
            null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final p in w.parts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Text(_label(p), style: t.bodyMedium)),
                    const SizedBox(width: 12),
                    Text(signed(p.earned), style: numStyle(t.bodyMedium, color: p.earned < 0 ? Palette.loss(context) : null)),
                  ]),
                ),
              if (w.other.abs() >= 0.01)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text(w.other.abs() < 1 ? 'Arredondamentos' : 'Outros ajustes', style: t.bodyMedium?.copyWith(color: muted))),
                    Text(signed(w.other), style: numStyle(t.bodyMedium, color: muted)),
                  ]),
                ),
              const Divider(height: 16),
              Row(children: [
                Expanded(child: Text(partial ? 'Rendeu até hoje' : 'Rendeu no mês', style: t.titleSmall)),
                Text(money(r.earnings), style: numStyle(t.titleMedium, color: Palette.gain(context))),
              ]),
              const SizedBox(height: 8),
              Text(
                'Um aporte começa a render no dia útil seguinte. E o que rende num dia também rende nos dias seguintes (juros sobre juros).',
                style: t.bodySmall?.copyWith(color: muted, height: 1.35),
              ),
            ]),
          ),
          if (taxShare > 0 && r.earnings > 0)
          _Step(
            Icons.receipt_long_outlined,
            'E o imposto?',
            'Esse rendimento é bruto: o imposto só é cobrado quando vocês sacam. '
                '${partial ? 'Se sacassem tudo hoje' : 'Se sacassem tudo no fim de $name'}, ele levaria cerca de ${pct(taxShare)} do que o '
                'dinheiro rendeu: uns ${money(r.earnings * taxShare)} deste mês. Quanto mais tempo o dinheiro fica, menor essa parte.',
          ),
        ]),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? text;
  final Widget? child;
  const _Step(this.icon, this.title, this.text, {this.child});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 20, color: c),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: numStyle(t.titleMedium)),
            const SizedBox(height: 4),
            if (text != null) Text(text!, style: t.bodyMedium?.copyWith(height: 1.35, color: Palette.muted(context))),
            ?child,
          ]),
        ),
      ]),
    );
  }
}
