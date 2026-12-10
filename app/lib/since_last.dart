// "Desde a última vez": o que a outra pessoa fez desde que você abriu o app pela última vez.
// Calculado no celular, comparando com o que foi visto da última vez (guardado só neste aparelho).

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'format.dart';
import 'model.dart';
import 'state.dart';
import 'theme.dart';

class SinceLastLine {
  final IconData icon;
  final int personId;
  /// Montado na hora de mostrar: o modo discreto pode mudar enquanto o cartão está na tela.
  final String Function() text;
  const SinceLastLine(this.icon, this.personId, this.text);
}

class SinceLast {
  final String? since; // dia da última visita (AAAA-MM-DD)
  final List<SinceLastLine> lines;
  const SinceLast(this.since, this.lines);
}

/// Um ponto por pessoa (se outra pessoa entrar neste celular, não herda o ponto de quem saiu).
String _key(int me) => 'desde_ultima_vez_$me';

int _maxId(Iterable<int> ids) => ids.fold(0, (a, b) => a > b ? a : b);

/// Compara os dados com o que foi visto da última vez e guarda o ponto de agora.
/// Na primeira vez só guarda (null). Também devolve null quando não há novidade.
Future<SinceLast?> computeSinceLast(AppState s) async {
  final d = s.data!;
  final prefs = await SharedPreferences.getInstance();
  Map<String, dynamic>? seen;
  try {
    final raw = prefs.getString(_key(d.me.id));
    if (raw != null) seen = jsonDecode(raw) as Map<String, dynamic>;
  } catch (_) {}
  await prefs.setString(
    _key(d.me.id),
    jsonEncode({
      'mov': _maxId(d.movements.map((m) => m.id)),
      'compra': _maxId(d.purchases.map((p) => p.id)),
      'meta': _maxId(d.goals.map((g) => g.id)),
      'inv': _maxId(d.investments.map((i) => i.id)),
      'invmov': _maxId(d.invMoves.map((m) => m.id)),
      'feitos': [for (final c in d.checklist) if (c.done) c.id],
      'quando': d.today,
    }),
  );
  if (seen == null) return null;
  final before = seen;
  int last(String k) => (before[k] as num?)?.toInt() ?? 0;
  final doneBefore = {for (final x in (before['feitos'] as List? ?? const [])) (x as num).toInt()};
  final me = d.me.id;
  String who(int id) => cap(d.person(id).name);
  final invById = {for (final i in d.investments) i.id: i};
  final lines = <SinceLastLine>[];

  for (final m in d.movements) {
    if (m.id <= last('mov') || m.personId == me || m.origin == 'compra') continue;
    final n = who(m.personId), date = dateBr(m.date).substring(0, 5);
    lines.add(switch (m.type) {
      MoveType.aporte => SinceLastLine(Icons.add_circle_outline, m.personId, () => '$n aportou ${money(m.amount)} ($date)'),
      MoveType.saque => SinceLastLine(Icons.remove_circle_outline, m.personId, () => '$n sacou ${money(m.amount)} ($date)'),
      MoveType.pulo => SinceLastLine(Icons.event_busy_outlined, m.personId, () => '$n marcou que este mês não deu'),
    });
  }
  for (final g in d.goals) {
    if (g.id <= last('meta') || g.createdBy == null || g.createdBy == me) continue;
    lines.add(SinceLastLine(Icons.flag_outlined, g.createdBy!, () => '${who(g.createdBy!)} criou a meta ${g.name}'));
  }
  for (final p in d.purchases) {
    if (p.id <= last('compra') || p.createdBy == null || p.createdBy == me) continue;
    lines.add(SinceLastLine(Icons.shopping_bag_outlined, p.createdBy!, () => '${who(p.createdBy!)} registrou ${p.description} (${money(p.brl)})'));
  }
  for (final i in d.investments) {
    if (i.id <= last('inv') || i.personId == me) continue;
    lines.add(SinceLastLine(Icons.account_balance_outlined, i.personId, () => '${who(i.personId)} cadastrou o investimento ${i.name}'));
  }
  for (final m in d.invMoves) {
    final i = invById[m.investmentId];
    // a primeira aplicação de um investimento novo já aparece na linha "cadastrou"
    if (m.id <= last('invmov') || i == null || i.personId == me || i.id > last('inv')) continue;
    final n = who(i.personId);
    lines.add(switch (m.type) {
      'aplicacao' => SinceLastLine(Icons.add_circle_outline, i.personId, () => '$n aplicou ${money(m.amount)} em ${i.name}'),
      'resgate' => SinceLastLine(Icons.remove_circle_outline, i.personId, () => '$n resgatou ${money(m.amount)} de ${i.name}'),
      _ => SinceLastLine(Icons.update, i.personId, () => '$n atualizou o valor de ${i.name}'),
    });
  }
  for (final c in d.checklist) {
    if (!c.done || doneBefore.contains(c.id) || c.doneBy == null || c.doneBy == me) continue;
    lines.add(SinceLastLine(Icons.task_alt, c.doneBy!, () => '${who(c.doneBy!)} marcou como feito: ${c.item}'));
  }
  return lines.isEmpty ? null : SinceLast(before['quando'] as String?, lines);
}

/// Cartão no topo da tela "Eu" com as novidades da outra pessoa. Some ao tocar no X ou ao reabrir o app.
class SinceLastCard extends StatelessWidget {
  final AppState s;
  const SinceLastCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final n = s.sinceLast, d = s.data;
    if (n == null || d == null || n.lines.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final shown = n.lines.take(6).toList();
    final today = n.since == d.today;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.auto_awesome_outlined, size: 20, color: Palette.gold(context)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  n.since == null || today ? 'Desde a última vez' : 'Desde a última vez (${dateBr(n.since!).substring(0, 5)})',
                  style: t.titleMedium,
                ),
              ),
              IconButton(tooltip: 'Dispensar', icon: const Icon(Icons.close, size: 20), onPressed: s.dismissSinceLast),
            ]),
            for (final l in shown)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 5, 12, 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(l.icon, size: 18, color: Palette.person(context, d.people.indexWhere((p) => p.id == l.personId).clamp(0, 99))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(l.text(), style: t.bodyMedium)),
                ]),
              ),
            if (n.lines.length > shown.length)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('+ ${n.lines.length - shown.length} novidades', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
              ),
          ]),
        ),
      ),
    );
  }
}
