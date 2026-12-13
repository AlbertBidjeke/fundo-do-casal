// Cartões da aba Desafios: o desafio das 52 semanas, as medalhas e os recordes do casal.

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../conquistas.dart';
import '../format.dart';
import '../model.dart';
import '../seen.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'challenges.dart' show challengeEmoji;

/* ------------------------------------------------------------------ 52 semanas */

class WeeksCard extends StatefulWidget {
  final AppState s;
  const WeeksCard(this.s, {super.key});
  @override
  State<WeeksCard> createState() => _WeeksCardState();
}

class _WeeksCardState extends State<WeeksCard> {
  static const _hideKey = 'semanas_convite_oculto';
  bool _inviteHidden = true;
  bool _open = false; // a grade das 52 semanas aberta
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _inviteHidden = p.getBool(_hideKey) ?? false);
    });
  }

  Future<void> _hideInvite() async {
    setState(() => _inviteHidden = true);
    await (await SharedPreferences.getInstance()).setBool(_hideKey, true);
  }

  Future<void> _save(SavingsCard card, int k) async {
    final value = card.cells[k];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Semana ${k + 1}'),
        content: Text('Registrar um aporte de ${money(value / 100)} hoje e marcar a semana ${k + 1}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardei')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final err = await widget.s.run((api) => api.markCell(card.id, k));
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Semana ${k + 1} guardada!')));
  }

  Future<void> _tapSaved(SavingsCard card, int k) async {
    final d = widget.s.data!;
    final mark = card.marks[k]!;
    final who = mark.personId == d.me.id ? 'você' : cap(d.person(mark.personId).name);
    final unmark = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Semana ${k + 1}'),
        content: Text('Guardada por $who.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Desmarcar')),
          FilledButton(onPressed: () => Navigator.pop(c, false), child: const Text('Fechar')),
        ],
      ),
    );
    if (unmark != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final err = await widget.s.run((api) => api.unmarkCell(card.id, k));
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Semana livre de novo. O aporte continua registrado.')));
  }

  Future<void> _delete(SavingsCard card) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Parar o desafio das 52 semanas?'),
        content: const Text('Os aportes continuam registrados; só o desafio sai.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Parar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final err = await widget.s.run((api) => api.deleteCard(card.id));
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Desafio das 52 semanas encerrado.')));
  }

  Widget _week(SavingsCard card, int k, int now) {
    final t = Theme.of(context).textTheme;
    final gold = Palette.gold(context);
    final saved = card.marks.containsKey(k);
    final current = k == now - 1;
    return Semantics(
      button: true,
      label: 'Semana ${k + 1}${saved ? ', guardada' : ''}',
      child: Material(
        color: saved ? gold.withValues(alpha: 0.85) : Palette.soft(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: current && !saved ? BorderSide(color: gold, width: 2) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: _busy ? null : () => saved ? _tapSaved(card, k) : _save(card, k),
          child: Center(
            child: Text('${k + 1}',
                style: numStyle(t.labelSmall, weight: FontWeight.w600, color: saved ? Colors.black87 : k < now ? null : Palette.muted(context))),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final gold = Palette.gold(context);
    final card = weeksCard(d);
    if (card == null) {
      if (_inviteHidden) return const SizedBox.shrink();
      return SectionCard(
        title: 'Desafio das 52 semanas',
        trailing: IconButton(tooltip: 'Agora não', onPressed: _hideInvite, icon: const Icon(Icons.close, size: 20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Na semana 1 vocês guardam R\$ 1, na semana 2, R\$ 2, e assim até a semana 52. No fim, R\$ 1.378 a mais.',
              style: t.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(onPressed: () => showNewWeeks(context, s), icon: const Icon(Icons.calendar_view_week), label: const Text('Começar')),
        ]),
      );
    }
    final n = card.cells.length, done = card.marks.keys.where((k) => k < n).length;
    final now = currentWeek(card, d.today);
    final behind = weeksBehind(card, d.today);
    final thisWeekSaved = card.marks.containsKey(now - 1);
    // a próxima a guardar: a primeira das que já chegaram que ainda está livre
    final next = [for (var k = 0; k < now; k++) k].where((k) => !card.marks.containsKey(k)).firstOrNull;
    return SectionCard(
      title: '52 semanas',
      trailing: PopupMenuButton<String>(
        tooltip: 'Mais opções',
        onSelected: (_) => _delete(card),
        itemBuilder: (_) => const [PopupMenuItem(value: 'parar', child: Text('Parar o desafio'))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          [
            'Semana $now de 52',
            discreet.value ? '$done guardadas' : '${money(card.markedCents / 100)} de ${money(card.totalCents / 100)}',
          ].join(' · '),
          style: numStyle(t.bodyMedium, weight: FontWeight.w500, color: muted),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: done / n, minHeight: 8, color: gold, backgroundColor: Palette.soft(context)),
        ),
        const SizedBox(height: 12),
        if (card.complete)
          InfoBox(Icons.emoji_events, 'As 52 semanas guardadas! ${discreet.value ? '' : '${money(card.totalCents / 100)} a mais no fundo.'}', color: gold)
        else
          Row(children: [
            Expanded(
              child: Text(
                behind == 0
                    ? 'Em dia! A semana ${now + 1} começa ${_inDays(daysToNextWeek(card, d.today))}.'
                    : thisWeekSaved || behind > 1
                    ? '$behind ${behind == 1 ? 'semana' : 'semanas'} para pôr em dia'
                    : 'A semana $now ainda não foi guardada',
                style: t.bodyMedium,
              ),
            ),
            if (next != null)
              FilledButton(
                onPressed: _busy ? null : () => _save(card, next),
                child: Text(discreet.value ? 'Guardar a ${next + 1}' : 'Guardar ${money(card.cells[next] / 100)}'),
              ),
          ]),
        TextButton.icon(
          onPressed: () => setState(() => _open = !_open),
          icon: Icon(_open ? Icons.expand_less : Icons.expand_more),
          label: Text(_open ? 'Esconder as semanas' : 'Ver as 52 semanas'),
        ),
        if (_open)
          GridView.count(
            crossAxisCount: 9,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 5,
            crossAxisSpacing: 5,
            children: [for (var k = 0; k < n; k++) _week(card, k, now)],
          ),
      ]),
    );
  }
}

String _inDays(int n) => n == 1 ? 'amanhã' : 'em $n dias';

Future<void> showNewWeeks(BuildContext context, AppState s) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _NewWeeks(s));

class _NewWeeks extends StatefulWidget {
  final AppState s;
  const _NewWeeks(this.s);
  @override
  State<_NewWeeks> createState() => _NewWeeksState();
}

class _NewWeeksState extends State<_NewWeeks> {
  static const _bases = [1, 2, 5, 10];
  int _base = 1;
  bool _busy = false;

  Future<void> _create() async {
    final messenger = ScaffoldMessenger.of(context), nav = Navigator.of(context);
    setState(() => _busy = true);
    final err = await widget.s.run((api) => api.addCard(weekCells(_base * 100), weekly: true));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == null) nav.pop();
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Começou! Esta é a semana 1: guardem ${cents(_base * 100)}.')));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Desafio das 52 semanas', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text('Cada semana guarda um pouco mais que a anterior. Quanto vale a semana 1?', style: t.bodyMedium?.copyWith(color: Palette.muted(context))),
          const SizedBox(height: 16),
          SegmentedButton<int>(
            segments: [for (final b in _bases) ButtonSegment(value: b, label: Text('R\$ $b'))],
            selected: {_base},
            onSelectionChanged: (v) => setState(() => _base = v.first),
          ),
          const SizedBox(height: 16),
          Text('Semana 1: ${cents(_base * 100)} · semana 52: ${cents(52 * _base * 100)}', style: numStyle(t.bodyMedium)),
          Text('No fim: ${cents(1378 * _base * 100)} a mais no fundo.', style: numStyle(t.titleMedium, weight: FontWeight.w600)),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _create, child: Text(_busy ? 'Começando...' : 'Começar hoje')),
        ]),
      ),
    );
  }
}

/* ------------------------------------------------------------------ medalhas */

class MedalsCard extends StatefulWidget {
  final AppState s;
  const MedalsCard(this.s, {super.key});
  @override
  State<MedalsCard> createState() => _MedalsCardState();
}

class _MedalsCardState extends State<MedalsCard> {
  Set<String> _fresh = {}; // ganhas desde a última vez que a aba foi aberta: ficam com "Nova" até sair dela

  @override
  void initState() {
    super.initState();
    final won = [for (final m in medals(widget.s.data!)) if (m.won) m.id];
    _fresh = seen.freshMedals(won);
    WidgetsBinding.instance.addPostFrameCallback((_) => seen.sawMedals(won));
  }

  @override
  Widget build(BuildContext context) {
    final list = medals(widget.s.data!);
    final t = Theme.of(context).textTheme;
    final won = list.where((m) => m.won).length;
    return SectionCard(
      title: 'Medalhas',
      trailing: Text('$won de ${list.length}', style: numStyle(t.labelLarge, weight: FontWeight.w600, color: Palette.muted(context))),
      child: GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.82,
        children: [for (final m in list) _medal(context, m)],
      ),
    );
  }

  Widget _medal(BuildContext context, Medal m) {
    final t = Theme.of(context).textTheme;
    final fresh = _fresh.contains(m.id);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('${m.emoji} ${m.title}'),
          content: Text(m.won ? m.hint : 'Ainda não. ${m.hint}'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Fechar'))],
        ),
      ),
      child: Badge(
        isLabelVisible: fresh,
        label: const Text('Nova'),
        offset: const Offset(-4, 2),
        child: Container(
          decoration: BoxDecoration(
            color: m.won ? Palette.gold(context).withValues(alpha: 0.18) : Palette.soft(context),
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Opacity(opacity: m.won ? 1 : 0.25, child: Text(m.emoji, style: const TextStyle(fontSize: 26))),
            const SizedBox(height: 4),
            Text(m.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.labelSmall?.copyWith(color: m.won ? null : Palette.muted(context), height: 1.15)),
          ]),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ recordes */

class RecordsCard extends StatelessWidget {
  final AppState s;
  const RecordsCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final r = records(d);
    if (r.isEmpty) return const SizedBox.shrink();
    // o nome do recorde em cima e o valor embaixo: cabe inteiro num celular estreito
    Widget row(String emoji, String label, String value) {
      final t = Theme.of(context).textTheme;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: t.bodySmall?.copyWith(color: Palette.muted(context))),
              Text(value, style: numStyle(t.bodyLarge, weight: FontWeight.w600)),
            ]),
          ),
        ]),
      );
    }

    final b = r.biggest, c = r.bestChallenge;
    return SectionCard(
      title: 'Recordes do casal',
      child: Column(children: [
        if (r.bestStreak > 0) row('🔥', 'Mais meses seguidos', '${r.bestStreak} ${r.bestStreak == 1 ? 'mês' : 'meses'}'),
        if (r.bestMonth != null)
          row('📈', 'Mês com mais aportes', '${cap(monthName('${r.bestMonth}-01'))}/${r.bestMonth!.substring(2, 4)} · ${money(r.bestMonthCents / 100)}'),
        if (b != null) row('💰', 'Maior aporte', '${money(b.cents / 100)} · ${b.personId == d.me.id ? 'você' : cap(d.person(b.personId).name)}'),
        if (c != null) row(challengeEmoji(c.title), 'Desafio que mais economizou', '${c.title} · ${money(c.savedCents! / 100)}'),
      ]),
    );
  }
}
