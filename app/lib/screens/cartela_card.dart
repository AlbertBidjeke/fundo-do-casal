// Cartela da viagem no fundo do casal: casas de R$ 5 a R$ 50 que somam um extra; cada aporte extra risca uma casa.

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../calc.dart';
import '../format.dart';
import '../help.dart';
import '../milestones.dart';
import '../model.dart';
import '../savings_card.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'summary_sheet.dart';

/// A cartela que aparece: a mais nova (o desafio das 52 semanas tem o cartão dele).
SavingsCard? currentCard(AppData d) => d.cards.where((c) => !c.weekly).lastOrNull;

/// Casa que um aporte novo pode riscar sozinho: a primeira livre do mesmo valor. O aporte do mês (aberto pelo lembrete
/// ou no valor principal) não conta como extra.
({SavingsCard card, int cell})? cellForAporte(AppData d, int cents, {required String origin}) {
  final card = currentCard(d);
  if (card == null || card.complete || origin == 'lembrete' || cents == d.me.quickCents.firstOrNull) return null;
  final cell = freeCellFor(card, cents);
  return cell == null ? null : (card: card, cell: cell);
}

/// Próxima meta do casal que ainda não passou do prazo (a cartela ajuda ela).
Goal? _nextCoupleGoal(AppData d) {
  final month = d.today.substring(0, 7);
  final list = d.goals.where((g) => g.isCouple && g.deadline != null && g.deadline!.compareTo(month) >= 0 && !g.pausedIn(month)).toList()
    ..sort((a, b) => a.deadline!.compareTo(b.deadline!));
  return list.firstOrNull;
}

/// Comemora a cartela completa uma vez (no celular de quem riscou a última casa).
Future<void> celebrateCardIfDone(BuildContext context, AppState s) async {
  final d = s.data;
  final card = d == null ? null : currentCard(d);
  if (d == null || card == null || !card.complete) return;
  final prefs = await SharedPreferences.getInstance();
  final key = 'cartela_comemorada_${card.id}';
  if (prefs.getBool(key) ?? false) return;
  await prefs.setBool(key, true);
  if (!context.mounted) return;
  final goal = d.goals.where((g) => g.id == card.goalId).firstOrNull;
  final forGoal = goal == null ? '' : ' para ${goal.name}';
  await showCelebration(context, [
    Milestone(
      'cartela:${card.id}',
      'Cartela completa!',
      discreet.value ? 'Vocês riscaram todas as casas$forGoal.' : 'Vocês juntaram ${cents(card.totalCents)} extras$forGoal.',
      Icons.emoji_events,
      d.today,
    ),
  ]);
}

class CartelaCard extends StatefulWidget {
  final AppState s;
  const CartelaCard(this.s, {super.key});
  @override
  State<CartelaCard> createState() => _CartelaCardState();
}

class _CartelaCardState extends State<CartelaCard> {
  static const _hideKey = 'cartela_convite_oculto';
  int? _picked; // casa sorteada
  bool _busy = false;
  bool _inviteHidden = true;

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

  Future<void> _tapFree(SavingsCard card, int k) async {
    final s = widget.s, d = s.data!;
    final c = card.cells[k];
    // aporte do mesmo valor nos últimos 7 dias que ainda não riscou casa: dá para usar ele em vez de registrar outro
    final used = {for (final x in d.cards) for (final m in x.marks.values) m.movementId};
    final since = isoDate(parseIso(d.today).subtract(const Duration(days: 7)));
    final existing = d.movements
        .where((m) => m.personId == d.me.id && m.type == MoveType.aporte && m.cents == c && !used.contains(m.id) && m.date.compareTo(since) >= 0)
        .lastOrNull;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Casa de ${cents(c)}'),
        content: Text(existing == null
            ? 'Registrar um aporte de ${cents(c)} hoje e riscar esta casa?'
            : 'Você já registrou um aporte de ${cents(c)} em ${dateBr(existing.date)}. Riscar com ele ou registrar um novo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          if (existing != null) TextButton(onPressed: () => Navigator.pop(ctx, 'usar'), child: const Text('Usar esse')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'novo'), child: Text(existing == null ? 'Aportei, riscar' : 'Novo aporte')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    int? movId;
    final err = await s.run((api) async => movId = await api.markCell(card.id, k, movementId: choice == 'usar' ? existing!.id : null));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _picked = null;
    });
    if (err != null) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    if (choice == 'usar') {
      messenger.showSnackBar(SnackBar(content: Text('Casa riscada com o aporte de ${dateBr(existing!.date)}.')));
    } else {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        content: Text('Casa riscada! Aporte de ${cents(c)} registrado hoje.'),
        duration: const Duration(seconds: 8),
        persist: false,
        action: movId == null
            ? null
            : SnackBarAction(
                label: 'Desfazer',
                onPressed: () async {
                  final e = await s.run((api) => api.deleteMovement(movId!));
                  messenger.showSnackBar(SnackBar(content: Text(e ?? 'Pronto: o aporte saiu e a casa ficou livre.')));
                },
              ),
      ));
    }
    if (mounted) await celebrateCardIfDone(context, s);
  }

  Future<void> _tapMarked(SavingsCard card, int k) async {
    final s = widget.s, d = s.data!;
    final mark = card.marks[k]!;
    final who = mark.personId == d.me.id ? 'você' : cap(d.person(mark.personId).name);
    final mov = d.movements.where((m) => m.id == mark.movementId).firstOrNull;
    final unmark = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Casa de ${cents(card.cells[k])}'),
        content: Text('Riscada por $who${mov == null ? '' : ' com o aporte de ${dateBr(mov.date)}'}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Desmarcar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Fechar')),
        ],
      ),
    );
    if (unmark != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final err = await s.run((api) => api.unmarkCell(card.id, k));
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Casa livre de novo. O aporte continua registrado.')));
  }

  Future<void> _delete(SavingsCard card) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar a cartela?'),
        content: const Text('Os aportes continuam registrados; só a cartela sai.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apagar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final err = await widget.s.run((api) => api.deleteCard(card.id));
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Cartela apagada.')));
  }

  Widget _cell(SavingsCard card, int k) {
    final t = Theme.of(context).textTheme;
    final gold = Palette.gold(context);
    final marked = card.marks.containsKey(k);
    final picked = _picked == k && !marked;
    final value = card.cells[k] ~/ 100;
    final label = discreet.value ? '••' : '$value';
    return Semantics(
      button: true,
      label: discreet.value ? 'Casa ${k + 1}${marked ? ', riscada' : ''}' : 'Casa de $value reais${marked ? ', riscada' : ''}',
      child: AnimatedScale(
        scale: picked ? 1.08 : 1,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        child: Material(
          color: marked ? gold.withValues(alpha: 0.2) : Palette.soft(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: picked ? BorderSide(color: gold, width: 2.5) : BorderSide.none,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _busy ? null : () => marked ? _tapMarked(card, k) : _tapFree(card, k),
            child: Center(
              // riscada: um check e o valor riscado (no modo discreto, só o check)
              child: marked
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.check_circle_rounded, size: discreet.value ? 26 : 18, color: gold),
                      if (!discreet.value)
                        Text(
                          label,
                          style: numStyle(t.titleMedium, color: Palette.muted(context))
                              .copyWith(decoration: TextDecoration.lineThrough, decorationColor: gold, decorationThickness: 2.5),
                        ),
                    ])
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      if (!discreet.value) Text('R\$', style: t.labelSmall?.copyWith(color: Palette.muted(context), height: 1)),
                      Text(label, style: numStyle(t.titleMedium, weight: FontWeight.w700)),
                    ]),
            ),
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
    final card = currentCard(d);
    if (card == null) {
      final goal = _nextCoupleGoal(d);
      if (goal == null || _inviteHidden) return const SizedBox.shrink();
      return SectionCard(
        title: 'Cartela da viagem',
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          const HelpButton(Topic.cartela),
          IconButton(tooltip: 'Agora não', onPressed: _hideInvite, icon: const Icon(Icons.close, size: 20)),
        ]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            'Um extra para ${goal.name}, de um jeito leve: casas de R\$ 5 a R\$ 50 que somam o valor que vocês escolherem. '
            'Cada aporte extra risca uma casa do mesmo valor.',
            style: t.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(onPressed: () => showNewCartela(context, s), icon: const Icon(Icons.grid_view), label: const Text('Criar cartela')),
        ]),
      );
    }
    final goal = d.goals.where((g) => g.id == card.goalId).firstOrNull;
    final n = card.cells.length, done = card.marks.keys.where((k) => k < n).length;
    final picked = _picked != null && _picked! < n && !card.marks.containsKey(_picked) ? _picked : null;
    return SectionCard(
      title: goal == null ? 'Cartela da viagem' : 'Cartela · ${goal.name}',
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        const HelpButton(Topic.cartela),
        PopupMenuButton<String>(
          tooltip: 'Mais opções',
          onSelected: (v) => v == 'nova' ? showNewCartela(context, s) : _delete(card),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'nova', child: Text('Nova cartela')),
            PopupMenuItem(value: 'apagar', child: Text('Apagar cartela')),
          ],
        ),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          [
            discreet.value ? '$done de $n casas riscadas' : '${cents(card.markedCents)} de ${cents(card.totalCents)} · $done de $n casas',
            if (goal != null && goal.deadline != null && !card.complete) 'até ${deadlineBr(goal.deadline!)}',
          ].join(' · '),
          style: numStyle(t.bodyMedium, weight: FontWeight.w500, color: muted),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: n == 0 ? 0 : done / n, minHeight: 8, color: gold, backgroundColor: Palette.soft(context)),
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: n > 25 ? 6 : 5,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.15,
          children: [for (var k = 0; k < n; k++) _cell(card, k)],
        ),
        const SizedBox(height: 14),
        if (card.complete)
          InfoBox(
            Icons.emoji_events,
            discreet.value ? 'Cartela completa! Todas as casas riscadas.' : 'Cartela completa! ${cents(card.totalCents)} extras${goal == null ? '' : ' para ${goal.name}'}.',
            color: gold,
            action: TextButton(onPressed: () => showNewCartela(context, s), child: const Text('Começar outra')),
          )
        else
          Row(children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : () => setState(() => _picked = drawCell(card)),
              icon: const Icon(Icons.casino_outlined, size: 18),
              label: Text(picked == null ? 'Sortear a casa do dia' : 'Sortear outra'),
            ),
            if (picked != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : () => _tapFree(card, picked),
                  child: Text(discreet.value ? 'Aportar e riscar' : 'Aportar ${cents(card.cells[picked])}'),
                ),
              ),
            ],
          ]),
      ]),
    );
  }
}

/* ------------------------------------------------------------ nova cartela */

Future<void> showNewCartela(BuildContext context, AppState s) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _NewCartela(s));

class _NewCartela extends StatefulWidget {
  final AppState s;
  const _NewCartela(this.s);
  @override
  State<_NewCartela> createState() => _NewCartelaState();
}

class _NewCartelaState extends State<_NewCartela> {
  int _total = 500;
  late int? _goalId = _nextCoupleGoal(widget.s.data!)?.id;
  late List<int> _cells = makeCard(_total);
  bool _busy = false;

  Future<void> _create() async {
    final messenger = ScaffoldMessenger.of(context), nav = Navigator.of(context);
    setState(() => _busy = true);
    final err = await widget.s.run((api) => api.addCard(_cells, goalId: _goalId));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == null) nav.pop();
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Cartela criada! A cada aporte extra, risquem uma casa do mesmo valor.')));
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final month = d.today.substring(0, 7);
    final goals = d.goals.where((g) => g.isCouple && g.deadline != null && g.deadline!.compareTo(month) >= 0 && !g.pausedIn(month)).toList();
    final goal = goals.where((g) => g.id == _goalId).firstOrNull;
    final months = goal == null ? 0 : monthsUntil(d.today, goal.deadline!) + 1;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Nova cartela', style: t.headlineSmall),
            const SizedBox(height: 4),
            Text('Escolham quanto querem juntar de extra. As casas vão de R\$ 5 a R\$ 50.', style: t.bodyMedium?.copyWith(color: muted)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: Text('Extra', style: t.titleSmall)),
              Text(cents(_total * 100), style: numStyle(t.titleLarge)),
            ]),
            Slider(
              value: _total.toDouble(),
              min: cardMinReais.toDouble(),
              max: cardMaxReais.toDouble(),
              divisions: (cardMaxReais - cardMinReais) ~/ 50,
              label: cents(_total * 100),
              onChanged: (v) => setState(() {
                _total = v.round();
                _cells = makeCard(_total);
              }),
            ),
            if (goals.isNotEmpty) ...[
              DropdownButtonFormField<int?>(
                initialValue: _goalId,
                decoration: const InputDecoration(labelText: 'Para qual meta'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Sem meta')),
                  for (final g in goals) DropdownMenuItem<int?>(value: g.id, child: Text(g.name)),
                ],
                onChanged: (v) => setState(() => _goalId = v),
              ),
              if (goal != null && months > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'Até ${deadlineBr(goal.deadline!)}: uns ${cents(((_total / months) * 100).round())} por mês a mais.',
                  style: t.bodySmall?.copyWith(color: muted),
                ),
              ],
            ],
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: Text('${_cells.length} casas', style: t.titleSmall)),
              TextButton.icon(
                onPressed: () => setState(() => _cells = makeCard(_total)),
                icon: const Icon(Icons.shuffle, size: 18),
                label: const Text('Embaralhar'),
              ),
            ]),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in _cells)
                Container(
                  width: 44,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(10)),
                  child: Text('${c ~/ 100}', textAlign: TextAlign.center, style: numStyle(t.labelLarge)),
                ),
            ]),
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _create, child: Text(_busy ? 'Criando...' : 'Criar cartela')),
          ]),
        ),
      ),
    );
  }
}
