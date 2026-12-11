import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../equivalent.dart';
import '../format.dart';
import '../milestones.dart';
import '../seen.dart';
import '../state.dart';
import '../summary.dart';
import '../theme.dart';
import '../trip.dart';
import '../widgets.dart';
import 'why_earned_sheet.dart';

/* ------------------------------------------------------------ resumo do mês */

Future<void> showMonthSummary(BuildContext context, AppState s, {String? month}) {
  final last = previousMonth(s.data!.today), ym = month ?? last;
  if (ym.compareTo(last) <= 0) seen.openedSummary(ym); // o resumo do mês que ainda corre não conta como visto
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _SummarySheet(s, ym),
  );
}

/// Etiqueta "Novo" dos atalhos (resumo do mês, retrospectiva), da cor da bolinha da aba.
class NewBadge extends StatelessWidget {
  const NewBadge({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(left: 8),
    child: Badge(label: Text('Novo'), largeSize: 18, padding: EdgeInsets.symmetric(horizontal: 7)),
  );
}

/// Atalho na tela do casal.
class SummaryTile extends StatelessWidget {
  final AppState s;
  const SummaryTile(this.s, {super.key});
  @override
  Widget build(BuildContext context) {
    final ym = summaryMonth(s.data!);
    if (ym == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => showMonthSummary(context, s),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.calendar_month_outlined, color: Theme.of(context).colorScheme.onPrimaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text('Resumo de ${monthName('$ym-01')}', style: t.titleMedium)),
                    if (seen.newSummary(ym)) const NewBadge(),
                  ]),
                  Text('Quanto rendeu, quem aportou e as metas', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                ]),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SummarySheet extends StatefulWidget {
  final AppState s;
  final String month;
  const _SummarySheet(this.s, this.month);
  @override
  State<_SummarySheet> createState() => _SummarySheetState();
}

class _SummarySheetState extends State<_SummarySheet> {
  late String _ym = widget.month;

  /// O mês em pedaços da próxima viagem: o que entrou do bolso e o que o fundo rendeu sozinho.
  String? _tripLine(double pocket, double earnings) {
    final rnd = math.Random(_ym.hashCode); // a mesma frase toda vez que abrir o mesmo mês
    final a = pocket > 0 ? tripEquivalent(widget.s, pocket, random: rnd) : null;
    final b = earnings > 0 ? tripEquivalent(widget.s, earnings, random: rnd, min: 1) : null;
    if (a != null && b != null) return 'O que entrou do bolso paga $a. Só o rendimento já paga $b.';
    if (a != null) return 'O que entrou do bolso paga $a.';
    if (b != null) return 'Só o rendimento já paga $b.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, d = s.data!;
    final t = Theme.of(context).textTheme;
    final first = firstMonth(d) ?? _ym;
    final current = d.today.substring(0, 7);
    final r = monthSummary(s, _ym);
    final gain = Palette.gain(context);
    final name = monthName('$_ym-01');
    final partial = _ym == current;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconButton(
              tooltip: 'Mês anterior',
              onPressed: _ym.compareTo(first) > 0 ? () => setState(() => _ym = shiftMonth(_ym, -1)) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Column(children: [
                Text('Resumo de $name', style: t.titleLarge, textAlign: TextAlign.center),
                Text(partial ? '${_ym.substring(0, 4)} · mês em andamento' : _ym.substring(0, 4),
                    style: t.bodySmall?.copyWith(color: Palette.muted(context))),
              ]),
            ),
            IconButton(
              tooltip: 'Próximo mês',
              onPressed: _ym.compareTo(current) < 0 ? () => setState(() => _ym = shiftMonth(_ym, 1)) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
          const SizedBox(height: 16),
          if (r.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Text('Nenhum registro neste mês.', textAlign: TextAlign.center))
          else ...[
            // destaque: quanto rendeu
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(colors: Palette.couple, begin: Alignment.topLeft, end: Alignment.bottomRight),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(partial ? 'Rendeu até agora' : 'O fundo rendeu', style: t.labelLarge?.copyWith(color: Colors.white70)),
                const SizedBox(height: 4),
                Text(money(r.earnings), style: numStyle(t.displaySmall, weight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 4),
                Text('sem ninguém precisar fazer nada', style: t.bodySmall?.copyWith(color: Colors.white70)),
                // a conta do rendimento com os números do mês: dias úteis, taxa por dia, saldo e imposto
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => showWhyEarned(context, s, _ym),
                  icon: const Icon(Icons.help_outline, size: 16),
                  label: const Text('Por que rendeu isso?'),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: _whiteStat(context, partial ? 'Hoje' : 'No fim do mês', money(r.end.gross))),
                  Expanded(child: _whiteStat(context, 'Entrou do bolso', money(r.fromPocket))),
                  if (r.tripSpent > 0) Expanded(child: _whiteStat(context, 'Foi para a viagem', money(r.tripSpent))),
                ]),
              ]),
            ),
            const SizedBox(height: 20),
            Text('Quem aportou', style: t.titleMedium),
            const SizedBox(height: 8),
            for (var i = 0; i < d.people.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  PersonAvatar(d.people[i].name, Palette.person(context, i)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(cap(d.people[i].name), style: t.bodyLarge)),
                  (r.byPerson[d.people[i].id] ?? 0) > 0
                      ? Text(money(r.byPerson[d.people[i].id]!), style: numStyle(t.bodyLarge))
                      : Text(partial ? 'ainda não' : 'não aportou', style: t.bodyMedium?.copyWith(color: Palette.muted(context))),
                ]),
              ),
            if (r.streak > 0) ...[
              const SizedBox(height: 8),
              InfoBox(Icons.local_fire_department, '${r.streak} ${r.streak == 1 ? 'mês' : 'meses seguidos'} com os dois aportando.', color: Palette.gold(context)),
            ],
            // o mês em pedaços da próxima viagem (no modo discreto não, porque dá para adivinhar o valor)
            if (!discreet.value)
              if (_tripLine(r.fromPocket, r.earnings) case final line?) ...[
                const SizedBox(height: 8),
                InfoBox(Icons.luggage_outlined, line, color: Palette.gold(context)),
              ],
            if (r.goals.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Metas', style: t.titleMedium),
              const SizedBox(height: 8),
              for (final g in r.goals)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(g.goal.name, style: t.bodyLarge)),
                      Text('${pct(g.before)} → ${pct(g.after)}', style: numStyle(t.bodyMedium, color: g.after > g.before ? gain : null)),
                    ]),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: Stack(children: [
                        LinearProgressIndicator(value: g.after, minHeight: 8, color: gain.withValues(alpha: 0.45), backgroundColor: Palette.soft(context)),
                        LinearProgressIndicator(value: g.before, minHeight: 8, color: gain, backgroundColor: Colors.transparent),
                      ]),
                    ),
                  ]),
                ),
            ],
            ..._trip(context, r),
            if (r.milestones.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Marcos do mês', style: t.titleMedium),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final m in r.milestones) MilestoneBadge(m)]),
            ],
          ],
        ]),
      ),
    );
  }

  /// Compras da viagem feitas no mês, parcelas do mês e as do mês seguinte.
  List<Widget> _trip(BuildContext context, MonthSummary r) {
    final d = widget.s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final next = installmentsIn(d, shiftMonth(r.month, 1));
    if (r.purchases.isEmpty && r.installments.isEmpty && next.isEmpty) return const [];
    Widget row(IconData icon, String title, String sub, double v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(icon, size: 20, color: muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t.bodyMedium),
                Text(sub, style: t.bodySmall?.copyWith(color: muted)),
              ]),
            ),
            Text(money(v), style: numStyle(t.bodyMedium)),
          ]),
        );
    String who(int? id) => cap(d.person(id ?? d.me.id).name);
    final nextTotal = next.fold(0.0, (a, i) => a + i.value);
    return [
      const SizedBox(height: 20),
      Text('Viagem', style: t.titleMedium),
      const SizedBox(height: 4),
      for (final p in r.purchases)
        row(Icons.shopping_bag_outlined, p.description,
            p.fromFund ? 'comprado · saiu do fundo' : 'comprado · ${who(p.paidBy)}${p.installments > 1 ? ' · ${p.installments}x' : ''}', p.brl),
      for (final i in r.installments)
        row(Icons.credit_card, '${i.purchase.description} · parcela ${i.number}/${i.purchase.installments}', who(i.purchase.paidBy), i.value),
      if (next.isNotEmpty) ...[
        const SizedBox(height: 8),
        InfoBox(
          Icons.event_note_outlined,
          'Em ${deadlineBr(shiftMonth(r.month, 1))}: ${next.length} ${next.length == 1 ? 'parcela' : 'parcelas'} da viagem, ${money(nextTotal)} no total.',
          color: Palette.gold(context),
        ),
      ],
    ];
  }

  Widget _whiteStat(BuildContext context, String label, String value) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: t.bodySmall?.copyWith(color: Colors.white70)),
      Text(value, style: numStyle(t.titleMedium, color: Colors.white)),
    ]);
  }
}

/* ------------------------------------------------------------ marcos */

class MilestoneBadge extends StatelessWidget {
  final Milestone m;
  const MilestoneBadge(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final gold = Palette.gold(context);
    return Tooltip(
      message: '${m.detail} (${monthShort(m.date)})',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: gold.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(m.icon, size: 16, color: gold),
          const SizedBox(width: 6),
          Text(discreet.value && m.id.startsWith('valor') ? 'Marco do fundo' : m.title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: gold, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

/// Cartão de marcos na aba Desafios: os já alcançados e o próximo.
class MilestonesCard extends StatelessWidget {
  final AppState s;
  const MilestonesCard(this.s, {super.key});
  @override
  Widget build(BuildContext context) {
    final b = milestones(s);
    if (b.done.isEmpty && b.next == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final gold = Palette.gold(context);
    final recent = b.done.reversed.take(8).toList();
    return SectionCard(
      title: 'Marcos',
      trailing: b.done.isEmpty ? null : Text('${b.done.length}', style: numStyle(t.titleMedium, color: gold)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (b.next != null) ...[
          Row(children: [
            // valor do marco escondido no modo discreto
            Expanded(child: Text(discreet.value ? 'Próximo marco' : 'Próximo: ${b.next!.title}', style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600))),
            Text(discreet.value ? '' : b.next!.hint, style: t.bodySmall?.copyWith(color: Palette.muted(context))),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: b.next!.progress, minHeight: 8, color: gold, backgroundColor: Palette.soft(context)),
          ),
          if (b.next!.when != null) ...[
            const SizedBox(height: 6),
            Text('No ritmo de vocês, chegam lá em ${b.next!.when}.', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
          ],
          if (recent.isNotEmpty) const SizedBox(height: 16),
        ],
        if (recent.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final m in recent) MilestoneBadge(m)]),
        if (b.done.length > recent.length)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('+ ${b.done.length - recent.length} marcos mais antigos', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
          ),
      ]),
    );
  }
}

/* ------------------------------------------------------------ comemoração */

Future<void> showCelebration(BuildContext context, List<Milestone> news) {
  final main = news.last;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (ctx, _, _) {
      final t = Theme.of(ctx).textTheme;
      final gold = Palette.gold(ctx);
      return Stack(children: [
        const Positioned.fill(child: IgnorePointer(child: _Confetti())),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Material(
              color: Theme.of(ctx).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(color: gold.withValues(alpha: 0.16), shape: BoxShape.circle),
                    child: Icon(main.icon, size: 38, color: gold),
                  ),
                  const SizedBox(height: 16),
                  Text('Novo marco!', style: t.labelLarge?.copyWith(color: gold, letterSpacing: 0.5)),
                  const SizedBox(height: 4),
                  Text(discreet.value && main.id.startsWith('valor') ? 'Marco do fundo' : main.title,
                      style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(discreet.value && main.id.startsWith('valor') ? 'O fundo do casal chegou a um novo patamar.' : main.detail,
                      textAlign: TextAlign.center, style: t.bodyMedium),
                  if (news.length > 1) ...[
                    const SizedBox(height: 16),
                    Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [for (final m in news.take(news.length - 1)) MilestoneBadge(m)]),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Que demais!')),
                ]),
              ),
            ),
          ),
        ),
      ]);
    },
    transitionBuilder: (_, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: child),
    ),
  );
}

class _Confetti extends StatefulWidget {
  const _Confetti();
  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..forward();
  final _pieces = List.generate(90, (i) => _Piece(math.Random(i * 7919 + 13)));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, builder: (_, _) => CustomPaint(painter: _ConfettiPainter(_pieces, _c.value)));
}

class _Piece {
  final double x, delay, speed, drift, spin, size;
  final Color color;
  _Piece(math.Random r)
      : x = r.nextDouble(),
        delay = r.nextDouble() * 0.35,
        speed = 0.7 + r.nextDouble() * 0.6,
        drift = (r.nextDouble() - 0.5) * 0.25,
        spin = (r.nextDouble() - 0.5) * 14,
        size = 6 + r.nextDouble() * 6,
        color = const [Color(0xFFF2B53A), Color(0xFF4FC2A6), Color(0xFFE58AAE), Color(0xFF7FA8E0), Color(0xFFFFFFFF)][r.nextInt(5)];
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t;
  _ConfettiPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in pieces) {
      final local = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final y = -20 + local * p.speed * (size.height + 60);
      final x = (p.x + p.drift * local + math.sin(local * 9 + p.x * 6) * 0.02) * size.width;
      final paint = Paint()..color = p.color.withValues(alpha: local > 0.85 ? (1 - local) / 0.15 : 1);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(local * p.spin);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55), const Radius.circular(1.5)), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
