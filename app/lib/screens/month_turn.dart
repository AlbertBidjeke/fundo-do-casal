// Virada do mês em 3 passos (como foi o mês passado, o desafio deste mês e o próximo aporte) e o aniversário do fundo.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../model.dart';
import '../month_turn.dart';
import '../seen.dart';
import '../state.dart';
import '../summary.dart';
import '../theme.dart';
import '../widgets.dart';
import 'aporte_sheet.dart';
import 'challenges.dart';
import 'couple_cards.dart';
import 'summary_sheet.dart';

/// Abre a virada do mês. Concluir marca a virada deste mês como feita (o convite some).
Future<void> showMonthTurn(BuildContext context, AppState s) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _MonthTurn(s));

/// Convite no topo da minha carteira, do dia 1 ao 10, uma vez por mês (até fazer ou dispensar).
class MonthTurnPrompt extends StatelessWidget {
  final AppState s;
  const MonthTurnPrompt(this.s, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: seen,
    builder: (context, _) {
      final d = s.data!;
      final month = d.today.substring(0, 7);
      if (int.parse(d.today.substring(8, 10)) > 10 || summaryMonth(d) == null || !seen.newTurn(month)) return const SizedBox.shrink();
      final t = Theme.of(context).textTheme;
      final cs = Theme.of(context).colorScheme;
      final prev = monthName('${previousMonth(d.today)}-01');
      return SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.autorenew, color: cs.onPrimaryContainer),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Virada para ${monthName(d.today)}', style: t.titleMedium),
                Text('Três passos: como foi $prev, o desafio do mês e o próximo aporte.', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => seen.doneTurn(month), child: const Text('Agora não')),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => showMonthTurn(context, s), child: const Text('Começar')),
          ]),
        ]),
      );
    },
  );
}

/// Atalho na aba Casal: a virada pode ser feita (ou refeita) a qualquer hora.
class MonthTurnTile extends StatelessWidget {
  final AppState s;
  const MonthTurnTile(this.s, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: seen,
    builder: (context, _) {
      final d = s.data!;
      final t = Theme.of(context).textTheme;
      final cs = Theme.of(context).colorScheme;
      final isNew = int.parse(d.today.substring(8, 10)) <= 10 && summaryMonth(d) != null && seen.newTurn(d.today.substring(0, 7));
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => showMonthTurn(context, s),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.autorenew, color: cs.onPrimaryContainer),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text('Virada do mês', style: t.titleMedium)),
                      if (isNew) const NewBadge(),
                    ]),
                    Text('Como foi o mês, o desafio e o próximo aporte', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                  ]),
                ),
                const Icon(Icons.chevron_right),
              ]),
            ),
          ),
        ),
      );
    },
  );
}

class _MonthTurn extends StatefulWidget {
  final AppState s;
  const _MonthTurn(this.s);
  @override
  State<_MonthTurn> createState() => _MonthTurnState();
}

class _MonthTurnState extends State<_MonthTurn> {
  int _step = 0;
  static const _titles = ['Como foi o mês', 'Desafio do mês', 'Próximo aporte'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // começar um desafio ou registrar o aporte atualiza os dados: o passo mostra na hora
    listenable: widget.s,
    builder: (context, _) {
      final d = widget.s.data;
      if (d == null) return const SizedBox.shrink();
      final t = Theme.of(context).textTheme;
      final cs = Theme.of(context).colorScheme;
      final month = d.today.substring(0, 7);
      final body = switch (_step) {
        0 => _summary(context),
        1 => ChallengeCard(widget.s),
        _ => _next(context),
      };
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Virada para ${monthName(d.today)}', style: t.headlineSmall),
            const SizedBox(height: 4),
            Text('Passo ${_step + 1} de 3 · ${_titles[_step]}', style: t.labelLarge?.copyWith(color: Palette.muted(context))),
            const SizedBox(height: 8),
            Row(children: [
              for (var k = 0; k < 3; k++)
                Expanded(
                  child: Container(
                    height: 4,
                    margin: EdgeInsets.only(right: k < 2 ? 4 : 0),
                    decoration: BoxDecoration(color: k <= _step ? cs.primary : Palette.soft(context), borderRadius: BorderRadius.circular(99)),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            Flexible(child: SingleChildScrollView(child: body)),
            const SizedBox(height: 12),
            Row(children: [
              if (_step > 0) TextButton(onPressed: () => setState(() => _step--), child: const Text('Voltar')),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  if (_step < 2) {
                    setState(() => _step++);
                    return;
                  }
                  seen.doneTurn(month);
                  Navigator.pop(context);
                },
                child: Text(_step < 2 ? 'Próximo' : 'Concluir'),
              ),
            ]),
          ]),
        ),
      );
    },
  );

  /// Passo 1: o mês passado em poucos números e as metas que mais andaram.
  Widget _summary(BuildContext context) {
    final s = widget.s, d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final prev = previousMonth(d.today);
    final name = monthName('$prev-01');
    final r = monthSummary(s, prev);
    if (r.isEmpty) return Text('Nenhum registro em $name.', style: t.bodyMedium);
    final moved = [for (final g in r.goals) if (g.after > g.before + 0.0005) g]..sort((a, b) => (b.after - b.before).compareTo(a.after - a.before));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${cap(name)} de vocês:', style: t.bodyMedium?.copyWith(color: muted)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Stat('Do bolso', money(r.fromPocket))),
        Expanded(child: Stat('Rendeu', money(r.earnings), color: r.earnings >= 0 ? Palette.gain(context) : Palette.loss(context))),
      ]),
      if (r.streak > 0) ...[
        const SizedBox(height: 10),
        InfoBox(Icons.local_fire_department, '${r.streak} ${r.streak == 1 ? 'mês' : 'meses seguidos'} com os dois aportando.', color: Palette.gold(context)),
      ],
      if (moved.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('As metas que mais andaram', style: t.titleSmall),
        const SizedBox(height: 4),
        for (final g in moved.take(3))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text('${g.goal.name}: de ${pct(g.before)} para ${pct(g.after)} do caminho', style: t.bodyMedium),
          ),
      ],
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => showMonthSummary(context, s, month: prev),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: const Text('Ver o resumo completo'),
        ),
      ),
    ]);
  }

  /// Passo 3: quando é o próximo aporte, de quanto, e o botão para registrar.
  Widget _next(BuildContext context) {
    final s = widget.s, d = s.data!;
    final ask = monthlyAsk(s);
    final share = ask == null ? null : ask.$1 / math.max(1, d.people.length);
    final n = nextAporte(d, share: share);
    final name = monthName(d.today);
    final value = n.amount == null ? '' : n.programado || share == null ? ' de ${money(n.amount!)}' : ' de uns ${money(n.amount!)} (a sua parte do combinado)';
    final String text;
    if (n.programado) {
      text = n.doneThisMonth
          ? 'O aporte de $name já entrou. A compra programada$value volta em ${dateBr(n.date!)}.'
          : 'A compra programada no banco$value cai em ${dateBr(n.date!)}: o app registra sozinho, a confirmar.';
    } else if (n.doneThisMonth) {
      text = 'Você já aportou em $name.${n.date == null ? '' : ' O próximo lembrete é em ${dateBr(n.date!)}.'}';
    } else if (n.date == null) {
      text = 'Falta o aporte de $name$value. O lembrete está desligado: dá para ligar em Ajustes.';
    } else if (n.late(d.today)) {
      text = 'O lembrete foi em ${dateBr(n.date!)} e o aporte de $name$value ainda não entrou.';
    } else {
      text = 'O aporte de $name$value: o lembrete é em ${dateBr(n.date!)}.';
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InfoBox(
        n.doneThisMonth ? Icons.check_circle_outline : Icons.event_available,
        text,
        color: n.doneThisMonth ? Palette.gain(context) : n.late(d.today) ? Palette.warn(context) : Theme.of(context).colorScheme.primary,
      ),
      if (!n.doneThisMonth && !n.programado) ...[
        const SizedBox(height: 12),
        FilledButton.tonalIcon(onPressed: () => showAporteSheet(context, s), icon: const Icon(Icons.add), label: const Text('Registrar o aporte agora')),
      ],
    ]);
  }
}

/// Aniversário do fundo: na semana em que o primeiro aporte faz anos, o que vocês juntaram desde então.
class AnniversaryCard extends StatelessWidget {
  final AppState s;
  const AnniversaryCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, p = s.portfolio;
    final years = fundAnniversary(d);
    if (years == null || p == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final now = p.now();
    final aportes = d.movements.where((m) => m.type == MoveType.aporte).length;
    final done = d.goals.where((g) => s.goalCurrent(g) >= s.goalTargetBrl(g) - 0.005).length;
    return SectionCard(
      title: years == 1 ? '1 ano de fundo! 🎂' : '$years anos de fundo! 🎂',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('O primeiro aporte foi em ${dateBr(firstAporte(d)!)}. De lá para cá:', style: t.bodyMedium?.copyWith(color: Palette.muted(context))),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Stat('Colocado', money(now.contributed))),
          Expanded(child: Stat('Rendeu', money(now.earnings), color: Palette.gain(context))),
        ]),
        const SizedBox(height: 10),
        Text(
          '$aportes ${aportes == 1 ? 'aporte' : 'aportes'}'
          '${done == 0 ? '' : ' e $done ${done == 1 ? 'meta concluída' : 'metas concluídas'}'}. Parabéns aos dois!',
          style: t.bodyMedium,
        ),
      ]),
    );
  }
}
