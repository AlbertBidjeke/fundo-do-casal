// Desafios do mês do casal ("um mês sem delivery"...). No fim, o que economizaram pode virar aporte.

import 'dart:math' as math;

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

/// Cartão da aba Desafios: o desafio do mês em poucas linhas. As sugestões ficam atrás de "Novo desafio" e o
/// histórico de todos os desafios, no ícone do topo.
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
    return SectionCard(
      title: 'Desafio do mês',
      trailing: d.challenges.isEmpty
          ? null
          : IconButton(tooltip: 'Todos os desafios', onPressed: () => showChallengeHistory(context, s), icon: const Icon(Icons.history, size: 22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final c in pending) _ActiveChallenge(s, c),
        for (final c in closed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Text(c.done ? '✅' : '➖', style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(c.done ? c.title : '${c.title} (não deu)',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(color: c.done ? null : muted)),
              ),
              if (c.done && (c.savedCents ?? 0) > 0) Text(money(c.savedCents! / 100), style: numStyle(t.bodyMedium)),
            ]),
          ),
        if (pending.isEmpty) ...[
          if (closed.isEmpty)
            Text('Escolham um desafio para ${_monthOf(ym)}. O que economizarem vira aporte.', style: t.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _showIdeas(context, s),
                icon: const Icon(Icons.add, size: 18),
                label: Text(closed.isEmpty ? 'Novo desafio' : 'Mais um'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => surpriseChallenge(context, s),
                icon: const Icon(Icons.casino_outlined, size: 18),
                label: const Text('Surpresa'),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}

/// Sugestões que ainda não foram usadas no mês (ou todas, se já usaram todas).
List<(String, String)> _freeIdeas(AppData d) {
  final ym = d.today.substring(0, 7);
  final free = [for (final i in challengeIdeas) if (!d.challenges.any((c) => c.month == ym && c.title == i.$1)) i];
  return free.isEmpty ? challengeIdeas : free;
}

/// Sorteia uma sugestão e abre para começar ("Surpreenda a gente").
Future<void> surpriseChallenge(BuildContext context, AppState s, {math.Random? random}) {
  final ideas = _freeIdeas(s.data!);
  final pick = ideas[(random ?? math.Random()).nextInt(ideas.length)];
  return _start(context, s, pick.$1, surprise: true);
}

/// As sugestões para começar um desafio, numa folha que sobe de baixo.
Future<void> _showIdeas(BuildContext context, AppState s) async {
  final title = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) {
      final t = Theme.of(c).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Novo desafio', style: t.headlineSmall),
            const SizedBox(height: 4),
            Text('Vale para o mês todo, para os dois.', style: t.bodyMedium?.copyWith(color: Palette.muted(c))),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final (title, emoji) in _freeIdeas(s.data!)) ActionChip(label: Text('$emoji $title'), onPressed: () => Navigator.pop(c, title)),
              ActionChip(avatar: const Icon(Icons.edit_outlined, size: 16), label: const Text('Outro'), onPressed: () => Navigator.pop(c, '')),
            ]),
          ]),
        ),
      );
    },
  );
  if (title == null || !context.mounted) return;
  await _start(context, s, title.isEmpty ? null : title);
}

/// Todos os desafios, do mais novo ao mais antigo, com o que deu certo e o total economizado.
Future<void> showChallengeHistory(BuildContext context, AppState s) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) {
        final d = s.data!;
        final t = Theme.of(c).textTheme;
        final muted = Palette.muted(c);
        final list = [...d.challenges]..sort((a, b) => a.month == b.month ? b.id.compareTo(a.id) : b.month.compareTo(a.month));
        final done = list.where((x) => x.done).length;
        final saved = list.fold(0, (a, x) => a + (x.done ? x.savedCents ?? 0 : 0));
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          builder: (_, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), children: [
            Text('Todos os desafios', style: t.headlineSmall),
            const SizedBox(height: 4),
            Text(
              [
                '${list.length} ${list.length == 1 ? 'desafio' : 'desafios'}',
                '$done ${done == 1 ? 'deu certo' : 'deram certo'}',
                if (saved > 0) '${money(saved / 100)} economizados',
              ].join(' · '),
              style: numStyle(t.bodyMedium, weight: FontWeight.w500, color: muted),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < list.length; i++) ...[
              if (i == 0 || list[i].month != list[i - 1].month)
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Text('${cap(_monthOf(list[i].month))} de ${list[i].month.substring(0, 4)}', style: t.labelLarge?.copyWith(color: muted)),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Text(challengeEmoji(list[i].title), style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(list[i].title, style: t.bodyLarge)),
                  Text(
                    list[i].done
                        ? ((list[i].savedCents ?? 0) > 0 ? money(list[i].savedCents! / 100) : 'Deu certo')
                        : list[i].active
                        ? 'Em andamento'
                        : 'Não deu',
                    style: numStyle(t.bodyMedium, color: list[i].done ? Palette.gain(c) : muted),
                  ),
                ]),
              ),
            ],
          ]),
        );
      },
    );

/// Começar um desafio: o título (escolhido ou escrito) e, se quiserem, quanto esperam economizar.
Future<void> _start(BuildContext context, AppState s, String? title, {bool surprise = false}) async {
  final name = TextEditingController(text: title ?? '');
  final estimate = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title == null ? 'Novo desafio' : '${surprise ? 'Que tal este? ' : ''}${challengeEmoji(title)} $title'),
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

  Future<void> _failed(BuildContext context) async {
    final err = await s.run((api) => api.updateChallenge(c.id, status: 'nao_deu'));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Tudo bem. Tentem de novo, ou outro desafio, quando quiserem.')));
    }
  }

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
    // uma linha: o desafio, quanto falta e o "Conseguimos!"; "Não deu" e apagar ficam no menu. O desafio de um mês
    // que já passou mostra os dois botões, porque espera a resposta.
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(challengeEmoji(c.title), style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
              Text(
                past
                    ? 'Como foi em ${_monthOf(c.month)}?'
                    : left == 0
                    ? 'Último dia!$goal'
                    : 'Faltam $left ${left == 1 ? 'dia' : 'dias'}$goal',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: numStyle(t.bodySmall, weight: FontWeight.w400, color: muted),
              ),
            ]),
          ),
          // só o troféu, para o nome do desafio caber num celular estreito
          if (!past)
            IconButton.filledTonal(
              tooltip: 'Conseguimos!',
              onPressed: () => _finish(context, s, c),
              icon: const Icon(Icons.emoji_events_outlined),
            ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (v) async {
              if (v == 'nao_deu') return _failed(context);
              final err = await s.run((api) => api.deleteChallenge(c.id));
              if (err != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
            },
            itemBuilder: (_) => [
              if (!past) const PopupMenuItem(value: 'nao_deu', child: Text('Não deu')),
              const PopupMenuItem(value: 'apagar', child: Text('Apagar desafio')),
            ],
          ),
        ]),
        if (!past)
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: day / last, minHeight: 4, backgroundColor: Palette.soft(context)),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => _finish(context, s, c),
                  icon: const Icon(Icons.emoji_events_outlined),
                  label: const Text('Conseguimos!'),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: () => _failed(context), child: const Text('Não deu')),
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
