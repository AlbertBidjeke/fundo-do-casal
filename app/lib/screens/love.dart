// Carinhos nos aportes (ideia 132): quem guardou dinheiro recebe um emoji da outra pessoa. Sem valores aqui: o
// cartão diz quem e quando; o valor fica no registro, como sempre.

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

const loveEmojis = ['💜', '👏', '🎉', '🔥', '🥹'];

/// Aportes da outra pessoa nos últimos [days] dias que ainda não receberam carinho meu (o mais novo primeiro).
List<Movement> waitingLove(AppData d, {int days = 7}) {
  final partner = d.partner;
  if (partner == null) return const [];
  final since = DateTime.parse('${d.today}T12:00:00Z').subtract(Duration(days: days));
  final mine = {for (final r in d.reactions) if (r.personId == d.me.id) r.movementId};
  return [
    for (final m in d.movements.reversed)
      if (m.personId == partner.id && m.type == MoveType.aporte && !mine.contains(m.id) && !DateTime.parse('${m.date}T12:00:00Z').isBefore(since)) m,
  ];
}

/// Carinhos que recebi depois de [seenAt] (criado_em do servidor, "AAAA-MM-DD HH:MM:SS").
List<Reaction> newLove(AppData d, String seenAt) {
  final mineMoves = {for (final m in d.movements) if (m.personId == d.me.id) m.id};
  return [for (final r in d.reactions) if (r.personId != d.me.id && mineMoves.contains(r.movementId) && r.at.compareTo(seenAt) > 0) r];
}

Future<void> _react(BuildContext context, AppState s, Movement m, String? emoji) async {
  final err = await s.run((api) => api.react(m.id, emoji));
  if (err != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
}

/// Linha embaixo de um aporte: na da outra pessoa, mandar (ou trocar) o carinho; no meu, os carinhos que recebi.
class ReactionBar extends StatelessWidget {
  final AppState s;
  final Movement m;
  const ReactionBar(this.s, this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    if (m.type != MoveType.aporte || d.partner == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final here = d.reactions.where((r) => r.movementId == m.id).toList();
    if (m.personId == d.me.id) {
      if (here.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(left: 54, bottom: 6),
        child: Text('${here.map((r) => r.emoji).join(' ')}  ${cap(d.person(here.first.personId).name)} mandou carinho', style: t.bodySmall?.copyWith(color: muted)),
      );
    }
    final mine = here.where((r) => r.personId == d.me.id).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(left: 46, bottom: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<String>(
          tooltip: 'Mandar carinho',
          onSelected: (e) => _react(context, s, m, e == '' ? null : e),
          itemBuilder: (_) => [
            for (final e in loveEmojis) PopupMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 22))),
            if (mine != null) const PopupMenuItem(value: '', child: Text('Tirar carinho')),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(mine == null ? '♡  Mandar carinho' : '${mine.emoji}  Você mandou carinho', style: t.labelMedium?.copyWith(color: mine == null ? muted : null)),
          ),
        ),
      ),
    );
  }
}

/// Cartão da minha carteira: carinhos novos que recebi e o aporte da outra pessoa esperando um carinho meu.
class LoveCard extends StatefulWidget {
  final AppState s;
  const LoveCard(this.s, {super.key});
  @override
  State<LoveCard> createState() => _LoveCardState();
}

class _LoveCardState extends State<LoveCard> {
  static const _seenKey = 'carinhos_vistos', _skipKey = 'carinhos_pulados';
  String? _seen; // null: ainda carregando
  Set<int> _skipped = {};

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      final d = widget.s.data!;
      // primeira vez: o que já existia não é novidade
      final seen = p.getString(_seenKey) ?? d.reactions.map((r) => r.at).fold<String>('', (a, b) => b.compareTo(a) > 0 ? b : a);
      p.setString(_seenKey, seen);
      setState(() {
        _seen = seen;
        _skipped = {for (final x in p.getStringList(_skipKey) ?? const <String>[]) ?int.tryParse(x)};
      });
    });
  }

  Future<void> _markSeen(List<Reaction> fresh) async {
    final last = fresh.map((r) => r.at).fold<String>(_seen ?? '', (a, b) => b.compareTo(a) > 0 ? b : a);
    (await SharedPreferences.getInstance()).setString(_seenKey, last);
    if (mounted) setState(() => _seen = last);
  }

  Future<void> _skip(Movement m) async {
    final p = await SharedPreferences.getInstance();
    final list = {..._skipped, m.id}.toList()..sort();
    await p.setStringList(_skipKey, [for (final x in list.reversed.take(50)) '$x']);
    if (mounted) setState(() => _skipped = list.toSet());
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, d = s.data!;
    if (_seen == null || d.partner == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final fresh = newLove(d, _seen!);
    final waiting = waitingLove(d).where((m) => !_skipped.contains(m.id)).firstOrNull;
    if (fresh.isEmpty && waiting == null) return const SizedBox.shrink();
    final partner = cap(d.partner!.name);
    return SectionCard(
      title: 'Carinhos',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (fresh.isNotEmpty) ...[
          for (final r in fresh.reversed.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '$partner mandou ${r.emoji} no seu aporte${_dateOf(d, r.movementId)}',
                style: t.bodyLarge,
              ),
            ),
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => _markSeen(fresh), child: const Text('Recebido 💜'))),
        ],
        if (waiting != null) ...[
          if (fresh.isNotEmpty) const Divider(height: 20),
          Text('$partner guardou dinheiro dia ${dateBr(waiting.date).substring(0, 5)}. Mande um carinho:', style: t.bodyLarge),
          const SizedBox(height: 8),
          Row(children: [
            for (final e in loveEmojis)
              IconButton(
                tooltip: 'Mandar $e',
                onPressed: () => _react(context, s, waiting, e),
                icon: Text(e, style: const TextStyle(fontSize: 24)),
              ),
            const Spacer(),
            TextButton(onPressed: () => _skip(waiting), child: const Text('Agora não')),
          ]),
        ],
      ]),
    );
  }

  static String _dateOf(AppData d, int movementId) {
    final m = d.movements.where((x) => x.id == movementId).firstOrNull;
    return m == null ? '.' : ' de ${dateBr(m.date).substring(0, 5)}.';
  }
}
