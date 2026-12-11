// Desafios do mês do casal ("um mês sem delivery"...). No fim, o que economizaram pode virar aporte.

import 'package:material_ui/material_ui.dart';

import '../equivalent.dart';
import '../format.dart';
import '../milestones.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'summary_sheet.dart';

/// Sugestões (título, emoji). O casal também pode escrever o seu.
const challengeIdeas = <(String, String)>[
  ('Um mês sem delivery', '🛵'),
  ('Café feito em casa', '☕'),
  ('Marmita no trabalho', '🍱'),
  ('Sem compras por impulso', '🛍️'),
  ('Sem corrida de app em trajeto curto', '🚶'),
  ('Um fim de semana sem gastar', '🏡'),
  ('Cancelar uma assinatura parada', '📺'),
];

String challengeEmoji(String title) => challengeIdeas.where((i) => i.$1 == title).firstOrNull?.$2 ?? '🎯';

String _monthOf(String ym) => monthName('$ym-01');

/// Cartão da aba Desafios: o desafio do mês, os concluídos e as sugestões para começar um.
class ChallengeCard extends StatelessWidget {
  final AppState s;
  const ChallengeCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final ym = d.today.substring(0, 7);
    // os deste mês e os de meses que passaram sem resposta
    final pending = d.challenges.where((c) => c.active && c.month.compareTo(ym) <= 0).toList();
    final closed = d.challenges.where((c) => c.month == ym && !c.active).toList();
    final done = d.challenges.where((c) => c.done).toList();
    final saved = done.fold(0, (a, c) => a + (c.savedCents ?? 0));
    final ideas = [for (final i in challengeIdeas) if (!d.challenges.any((c) => c.month == ym && c.title == i.$1)) i];
    final chips = <Widget>[
      for (final (title, emoji) in ideas) ActionChip(label: Text('$emoji $title'), onPressed: () => _start(context, s, title)),
      ActionChip(avatar: const Icon(Icons.edit_outlined, size: 16), label: const Text('Outro'), onPressed: () => _start(context, s, null)),
    ];
    return SectionCard(
      title: 'Desafio do mês',
      trailing: done.isEmpty
          ? null
          : Text('${done.length} ${done.length == 1 ? 'feito' : 'feitos'}${saved > 0 ? ' · ${money(saved / 100)}' : ''}',
              style: numStyle(t.labelLarge, weight: FontWeight.w600, color: Palette.gain(context))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final c in pending) _ActiveChallenge(s, c),
        for (final c in closed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Text(c.done ? '✅' : '➖', style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(c.done ? c.title : '${c.title} (não deu)', style: t.bodyMedium?.copyWith(color: c.done ? null : muted)),
              ),
              if (c.done && (c.savedCents ?? 0) > 0) Text(money(c.savedCents! / 100), style: numStyle(t.bodyMedium)),
            ]),
          ),
        if (pending.isEmpty) ...[
          if (closed.isNotEmpty) const SizedBox(height: 8),
          Text(
            closed.isEmpty
                ? 'Escolham um desafio para ${_monthOf(ym)}. No fim do mês, o que economizarem vira aporte.'
                : 'Querem mais um desafio em ${_monthOf(ym)}?',
            style: t.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 10),
          if (closed.isEmpty)
            Wrap(spacing: 8, runSpacing: 6, children: chips)
          else
            // depois do primeiro desafio do mês, as sugestões ficam numa linha só (deslizando para o lado)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [for (final c in chips) Padding(padding: const EdgeInsets.only(right: 8), child: c)]),
            ),
        ],
      ]),
    );
  }
}

/// Começar um desafio: o título (escolhido ou escrito) e, se quiserem, quanto esperam economizar.
Future<void> _start(BuildContext context, AppState s, String? title) async {
  final name = TextEditingController(text: title ?? '');
  final estimate = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title == null ? 'Novo desafio' : '${challengeEmoji(title)} $title'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title == null) ...[
          TextField(
            controller: name,
            autofocus: true,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Qual é o desafio?', hintText: 'Ex.: sem lanche na rua'),
          ),
          const SizedBox(height: 8),
        ],
        TextField(
          controller: estimate,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Economia esperada', helperText: 'Opcional', prefixText: 'R\$ '),
        ),
        const SizedBox(height: 12),
        Text('O desafio vale para o mês todo, para os dois.', style: Theme.of(c).textTheme.bodySmall?.copyWith(color: Palette.muted(c))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Começar')),
      ],
    ),
  );
  final text = name.text.trim();
  final cents = parseCents(estimate.text);
  name.dispose();
  estimate.dispose();
  if (ok != true || text.length < 2) return;
  final err = await s.run((api) => api.addChallenge(text, estimateCents: cents));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Desafio começado. Boa sorte aos dois!')));
  }
}

class _ActiveChallenge extends StatelessWidget {
  final AppState s;
  final Challenge c;
  const _ActiveChallenge(this.s, this.c);

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final ym = d.today.substring(0, 7);
    final past = c.month.compareTo(ym) < 0;
    final day = int.parse(d.today.substring(8, 10));
    final last = DateTime.utc(int.parse(ym.substring(0, 4)), int.parse(ym.substring(5, 7)) + 1, 0).day;
    final left = last - day;
    final goal = c.estimateCents == null || c.estimateCents == 0 ? '' : ' · meta: ${money(c.estimateCents! / 100)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(challengeEmoji(c.title), style: const TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, style: t.titleSmall),
              Text(
                past
                    ? 'Como foi o desafio de ${_monthOf(c.month)}?'
                    : left == 0
                    ? 'Último dia!$goal'
                    : 'Faltam $left ${left == 1 ? 'dia' : 'dias'}$goal',
                style: numStyle(t.bodySmall, weight: FontWeight.w400, color: muted),
              ),
            ]),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (_) async {
              final err = await s.run((api) => api.deleteChallenge(c.id));
              if (err != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'apagar', child: Text('Apagar desafio'))],
          ),
        ]),
        if (!past) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: day / last, minHeight: 6, backgroundColor: Theme.of(context).colorScheme.surface),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _finish(context, s, c),
                icon: const Icon(Icons.emoji_events_outlined),
                label: const Text('Conseguimos!'),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () async {
                final err = await s.run((api) => api.updateChallenge(c.id, status: 'nao_deu'));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Tudo bem. Tentem de novo, ou outro desafio, quando quiserem.')));
                }
              },
              child: const Text('Não deu'),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Concluir: quanto economizaram e se isso entra no fundo como aporte (de quem concluiu, hoje).
Future<void> _finish(BuildContext context, AppState s, Challenge c) async {
  final value = TextEditingController(text: c.estimateCents == null || c.estimateCents == 0 ? '' : (c.estimateCents! / 100).toStringAsFixed(2).replaceAll('.', ','));
  final r = await showModalBottomSheet<(int?, bool)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _FinishSheet(s, c, value),
  );
  value.dispose();
  if (r == null || !context.mounted) return;
  final (cents, save) = r;
  final messenger = ScaffoldMessenger.of(context);
  final err = await s.run((api) => api.updateChallenge(c.id, status: 'feito', savedCents: cents, save: save && (cents ?? 0) > 0));
  if (err != null) {
    messenger.showSnackBar(SnackBar(content: Text(err)));
    return;
  }
  final eq = save && cents != null ? tripEquivalent(s, cents / 100) : null;
  messenger.showSnackBar(SnackBar(
    duration: const Duration(seconds: 6),
    content: Text([
      'Desafio concluído! 🎉',
      if (save && cents != null) '${money(cents / 100, always: true)} entraram no fundo.',
      if (eq != null) 'Isso paga $eq.',
    ].join(' ')),
  ));
  if (save && context.mounted) {
    final news = await newMilestones(s);
    if (news.isNotEmpty && context.mounted) await showCelebration(context, news);
  }
}

class _FinishSheet extends StatefulWidget {
  final AppState s;
  final Challenge c;
  final TextEditingController value;
  const _FinishSheet(this.s, this.c, this.value);
  @override
  State<_FinishSheet> createState() => _FinishSheetState();
}

class _FinishSheetState extends State<_FinishSheet> {
  bool _save = true;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final me = widget.s.data!.me;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${challengeEmoji(widget.c.title)} ${widget.c.title}', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text('Parabéns aos dois! Quanto vocês economizaram?', style: t.bodyMedium?.copyWith(color: Palette.muted(context))),
          const SizedBox(height: 16),
          TextField(
            controller: widget.value,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Economia', prefixText: 'R\$ '),
          ),
          SwitchListTile(
            value: _save,
            onChanged: (v) => setState(() => _save = v),
            title: const Text('Guardar no fundo'),
            subtitle: Text('Entra como aporte de ${cap(me.name)}, com a data de hoje.'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              final cents = parseCents(widget.value.text);
              if (_save && (cents == null || cents <= 0)) {
                setState(() => _error = 'Digite quanto economizaram para guardar no fundo.');
                return;
              }
              Navigator.pop(context, (cents, _save));
            },
            child: Text(_save ? 'Concluir e guardar' : 'Concluir'),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      ),
    );
  }
}
