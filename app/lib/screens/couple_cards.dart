import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../calc.dart';
import '../format.dart';
import '../inflation.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Aportes de uma pessoa em um mês (AAAA-MM).
double paidIn(AppData d, int personId, String month) => d.movements
    .where((m) => m.personId == personId && m.type == MoveType.aporte && m.date.startsWith(month))
    .fold(0.0, (a, m) => a + m.amount);

/// O que as metas do casal pedem neste mês, somadas (cada uma conta só com a sua parte do fundo),
/// contando do começo do mês (assim o pedido não muda depois que alguém aporta).
(double, List<Goal>)? monthlyAsk(AppState s) {
  final d = s.data!;
  final t = parseIso(d.today);
  final month = d.today.substring(0, 7);
  final prevEnd = isoDate(DateTime.utc(t.year, t.month, 0)); // último dia do mês passado
  var total = 0.0;
  final goals = <Goal>[];
  for (final g in d.goals) {
    // sem prazo não pede um tanto por mês; pausada fica fora do combinado até voltar
    if (!g.isCouple || g.deadline == null || g.deadline!.compareTo(month) < 0 || g.pausedIn(month)) continue;
    final target = s.goalTargetBrl(g);
    final start = s.goalValueAt(g, prevEnd);
    if (start >= target || s.goalCurrent(g) >= target) continue; // já chegou (no começo do mês ou agora)
    final need = monthlyContribution(start, target, math.max(1, monthsUntil(prevEnd, g.deadline!)), s.monthlyRate);
    if (need > 0) {
      total += need;
      goals.add(g);
    }
  }
  return goals.isEmpty ? null : (total, goals);
}

/// "Viagem", "Viagem e Reserva", "Viagem, Carro e Reserva".
String namesList(List<String> names) => names.length <= 1
    ? names.join()
    : '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';

/// Combinado do mês: quanto cada um já colocou e quanto a meta pede de cada um.
class CombinadoCard extends StatelessWidget {
  final AppState s;
  const CombinadoCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final month = d.today.substring(0, 7);
    final ask = monthlyAsk(s);
    final each = ask == null ? null : ask.$1 / math.max(1, d.people.length);
    final skipped = {for (final m in d.movements) if (m.type == MoveType.pulo && m.date.startsWith(month)) m.personId};
    return SectionCard(
      title: 'Combinado de ${monthName(d.today)}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          ask == null
              ? 'Nenhuma meta do casal pede aporte agora. Aqui aparece quem já colocou dinheiro este mês.'
              : '${ask.$2.length == 1 ? 'A meta ${ask.$2.first.name} pede' : 'As metas ${namesList([for (final g in ask.$2) g.name])} pedem'} '
                  '${money(ask.$1)} este mês${d.people.length > 1 ? ': ${money(each!)} de cada um' : ''}.',
          style: t.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: 8),
        for (var k = 0; k < d.people.length; k++)
          Builder(builder: (context) {
            final p = d.people[k];
            final color = Palette.person(context, k);
            final paid = paidIn(d, p.id, month);
            final done = paid > 0 && (each == null || paid >= each - 0.005);
            final Widget status = done
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_circle, size: 16, color: Palette.gain(context)),
                    const SizedBox(width: 4),
                    Text(discreet.value ? 'feito' : money(paid), style: numStyle(t.labelLarge)),
                  ])
                : Text(
                    paid > 0
                        ? (discreet.value ? 'em parte' : '${money(paid)} de ${money(each!)}')
                        : skipped.contains(p.id)
                        ? 'pulou este mês'
                        : 'ainda não',
                    style: numStyle(t.labelLarge, weight: FontWeight.w500, color: paid > 0 ? null : muted),
                  );
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                PersonAvatar(p.name, color, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: Text(p.id == d.me.id ? 'Você' : cap(p.name), style: t.titleSmall)),
                      status,
                    ]),
                    if (each != null) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (paid / each).clamp(0.0, 1.0),
                          minHeight: 8,
                          color: color,
                          backgroundColor: Palette.soft(context),
                        ),
                      ),
                    ],
                  ]),
                ),
              ]),
            );
          }),
      ]),
    );
  }
}

/// Calendário de aportes: um ponto por pessoa em cada mês dos últimos 12 (desde 2026).
class AportesCalendarCard extends StatelessWidget {
  final AppState s;
  const AportesCalendarCard(this.s, {super.key});

  static const _names = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final t0 = parseIso(d.today);
    final months = <String>[
      for (var k = 11; k >= 0; k--)
        if (isoDate(DateTime.utc(t0.year, t0.month - k, 1)).compareTo('2026-01-01') >= 0) isoDate(DateTime.utc(t0.year, t0.month - k, 1)).substring(0, 7),
    ];
    final current = d.today.substring(0, 7);
    final paid = <int, Map<String, double>>{};
    final skip = <int, Set<String>>{};
    for (final m in d.movements) {
      final ym = m.date.substring(0, 7);
      if (m.type == MoveType.aporte) {
        final byMonth = paid[m.personId] ??= {};
        byMonth[ym] = (byMonth[ym] ?? 0) + m.amount;
      } else if (m.type == MoveType.pulo) {
        (skip[m.personId] ??= {}).add(ym);
      }
    }
    final years = months.map((m) => m.substring(0, 4)).toSet();
    return SectionCard(
      title: 'Calendário de aportes',
      trailing: Text(years.join('–'), style: numStyle(t.titleSmall, color: muted)),
      child: LayoutBuilder(builder: (context, box) {
        const lead = 38.0;
        final col = (box.maxWidth - lead) / months.length;
        final short = col < 24;
        Widget cell(Widget child) => SizedBox(width: col, child: Center(child: child));
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const SizedBox(width: lead),
            for (final ym in months)
              cell(Text(
                short ? _names[int.parse(ym.substring(5)) - 1][0] : _names[int.parse(ym.substring(5)) - 1],
                style: t.labelSmall?.copyWith(color: muted, fontWeight: ym == current ? FontWeight.w800 : FontWeight.w500),
              )),
          ]),
          const SizedBox(height: 6),
          for (var k = 0; k < d.people.length; k++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: lead, child: Align(alignment: Alignment.centerLeft, child: PersonAvatar(d.people[k].name, Palette.person(context, k), size: 26))),
                for (final ym in months)
                  cell(Builder(builder: (context) {
                    final p = d.people[k];
                    final color = Palette.person(context, k);
                    final v = paid[p.id]?[ym] ?? 0;
                    final skipped = skip[p.id]?.contains(ym) ?? false;
                    final tip = '${cap(p.name)} · ${deadlineBr(ym)}: ${v > 0 ? money(v) : skipped ? 'pulou' : ym == current ? 'ainda não' : 'sem aporte'}';
                    final Widget dot = v > 0
                        ? Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle))
                        : skipped
                        ? Container(width: 10, height: 2.5, decoration: BoxDecoration(color: muted, borderRadius: BorderRadius.circular(2)))
                        : Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: ym == current ? color.withValues(alpha: 0.6) : muted.withValues(alpha: 0.45), width: 1.5),
                            ),
                          );
                    return Tooltip(message: tip, triggerMode: TooltipTriggerMode.tap, child: SizedBox(width: col, height: 22, child: Center(child: dot)));
                  })),
              ]),
            ),
          const SizedBox(height: 8),
          Text(
            [
              for (final p in d.people)
                '${p.id == d.me.id ? 'Você' : cap(p.name)}: ${months.where((ym) => (paid[p.id]?[ym] ?? 0) > 0).length} de ${months.length} meses',
            ].join(' · '),
            style: t.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 4),
          Wrap(spacing: 14, runSpacing: 4, children: [
            for (final (kind, label) in const [(0, 'aportou'), (1, 'sem aporte'), (2, 'pulou de propósito')])
              Row(mainAxisSize: MainAxisSize.min, children: [
                switch (kind) {
                  0 => Container(width: 10, height: 10, decoration: BoxDecoration(color: muted, shape: BoxShape.circle)),
                  1 => Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: muted, width: 1.5))),
                  _ => Container(width: 10, height: 2.5, decoration: BoxDecoration(color: muted, borderRadius: BorderRadius.circular(2))),
                },
                const SizedBox(width: 5),
                Text(label, style: t.labelSmall?.copyWith(color: muted)),
              ]),
          ]),
        ]);
      }),
    );
  }
}

/// Ganho acima da inflação: Tesouro Reserva (Selic) × IPCA no ano, em % e no dinheiro do fundo.
class InflationCard extends StatefulWidget {
  final AppState s;
  const InflationCard(this.s, {super.key});
  @override
  State<InflationCard> createState() => _InflationCardState();
}

class _InflationCardState extends State<InflationCard> {
  static const _key = 'inflacao_12_meses';
  bool _twelve = false; // "12 meses" (false: "No ano"); a escolha fica guardada no celular

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted && (p.getBool(_key) ?? false)) setState(() => _twelve = true);
    });
  }

  void _pick(bool twelve) {
    setState(() => _twelve = twelve);
    SharedPreferences.getInstance().then((p) => p.setBool(_key, twelve));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final d = s.data!, selic = s.selic;
    if (selic == null) return const SizedBox.shrink();
    final year = inflationYear(d, selic, s.portfolio);
    // 12 meses: só quando é diferente do ano (de fevereiro em diante, quando o ano tem poucos meses de IPCA)
    final twelve = inflation12Months(d, selic, s.portfolio);
    final choice = year != null && twelve != null && twelve.from != year.from;
    final r = choice && _twelve ? twelve : year ?? twelve;
    if (r == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final gold = Palette.gold(context);
    final top = math.max(r.selic, r.ipca).abs();
    final period = !r.yearToDate
        ? '${monthShort('${r.from}-01')} a ${monthShort('${r.to}-01')}'
        : r.to.endsWith('-01')
        ? 'janeiro de ${r.year}'
        : 'jan a ${monthName('${r.to}-01').substring(0, 3)} de ${r.year}';
    Widget bar(String label, double v, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(width: 132, child: Text(label, style: t.bodyMedium)),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: top <= 0 ? 0 : math.max(4, box.maxWidth * (v.abs() / top)),
                height: 12,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(width: 52, child: Text(pct(v), textAlign: TextAlign.right, style: numStyle(t.labelLarge))),
      ]),
    );
    final above = r.real >= 0;
    return SectionCard(
      title: 'Acima da inflação',
      trailing: Text(period, style: t.labelMedium?.copyWith(color: muted)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (choice) ...[
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('No ano'), visualDensity: VisualDensity.compact, selected: !_twelve, onSelected: (_) => _pick(false)),
            ChoiceChip(label: const Text('12 meses'), visualDensity: VisualDensity.compact, selected: _twelve, onSelected: (_) => _pick(true)),
          ]),
          const SizedBox(height: 10),
        ],
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(pct(r.real, sign: true), style: numStyle(t.headlineMedium)),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(above ? 'de ganho real' : 'abaixo da inflação', style: t.bodyMedium?.copyWith(color: muted)),
          ),
        ]),
        Text(
          r.realAfterTax >= 0
              ? 'Depois do imposto: ${pct(r.realAfterTax, sign: true)} de ganho real'
              : 'Depois do imposto: ${pct(r.realAfterTax, sign: true)}, abaixo da inflação',
          style: numStyle(t.bodyMedium, weight: FontWeight.w500, color: r.realAfterTax >= 0 ? muted : Palette.loss(context)),
        ),
        const SizedBox(height: 10),
        bar('Tesouro Reserva', r.selic, gold),
        bar('Inflação (IPCA)', r.ipca, muted.withValues(alpha: 0.55)),
        if (r.money != null) ...[
          const SizedBox(height: 8),
          InfoBox(
            r.moneyAfterTax! >= 0 ? Icons.trending_up : Icons.trending_down,
            'No fundo de vocês, no período: ${money(r.money!.abs())} ${r.money! >= 0 ? 'acima' : 'abaixo'} da inflação antes do imposto '
            'e ${money(r.moneyAfterTax!.abs())} ${r.moneyAfterTax! >= 0 ? 'acima' : 'abaixo'} depois dele, se sacassem tudo no fim do período.',
            color: r.moneyAfterTax! >= 0 ? Palette.gain(context) : Palette.loss(context),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'IPCA do IBGE até ${monthName('${r.to}-01')}. O número de cada mês sai por volta do dia 10 do mês seguinte.',
          style: t.bodySmall?.copyWith(color: muted),
        ),
      ]),
    );
  }
}
