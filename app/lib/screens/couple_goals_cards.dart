// Cartões da aba Metas para os dois: surpresa a caminho (meta secreta, ideia 135) e revelada (ideia 138), datas do
// casal (ideia 137) e a lista de desejos (ideia 129), com o preço conferido de tempos em tempos (ideia 140).

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fund_split.dart' show addMonths;
import '../couple_dates.dart';
import '../format.dart';
import '../model.dart';
import '../native.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'couple_profile.dart';

/// "Ana está preparando uma surpresa": a outra pessoa tem meta secreta. Nada de nome, valor ou prazo.
class SurpriseCard extends StatelessWidget {
  final AppState s;
  const SurpriseCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final byOwner = <int, int>{};
    for (final (_, owner) in d.secretGoals) {
      byOwner[owner] = (byOwner[owner] ?? 0) + 1;
    }
    if (byOwner.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return SectionCard(
      child: Column(children: [
        for (final e in byOwner.entries)
          Row(children: [
            const Text('🎁', style: TextStyle(fontSize: 30)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  e.value == 1 ? '${cap(d.person(e.key).name)} está preparando uma surpresa' : '${cap(d.person(e.key).name)} está preparando ${e.value} surpresas',
                  style: t.titleSmall,
                ),
                const SizedBox(height: 2),
                Text('É uma meta secreta: você só fica sabendo o que é quando ${cap(d.person(e.key).name)} revelar.',
                    style: t.bodySmall?.copyWith(color: Palette.muted(context))),
              ]),
            ),
          ]),
      ]),
    );
  }
}

/// Quantos dias a comemoração da surpresa revelada fica na tela.
const revealDays = 7;

/// Surpresas reveladas nos últimos [revealDays] dias que esta pessoa ainda não fechou ([seen]: ids já vistos).
List<Goal> freshReveals(AppData d, Set<String> seen) => [
  for (final g in d.goals)
    if (!g.secret && !g.isCouple && g.revealedAt != null && !seen.contains('${g.id}'))
      if (daysBetween(g.revealedAt!, d.today) case final n when n >= 0 && n <= revealDays) g,
];

/// Comemoração da surpresa revelada (ideia 138): na mão ou sozinha no dia do aniversário, os dois veem.
class RevealCard extends StatefulWidget {
  final AppState s;
  const RevealCard(this.s, {super.key});
  @override
  State<RevealCard> createState() => _RevealCardState();
}

class _RevealCardState extends State<RevealCard> {
  static const _key = 'revelacoes_vistas';
  Set<String>? _seen;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => mounted ? setState(() => _seen = (p.getStringList(_key) ?? const []).toSet()) : null);
  }

  Future<void> _close(Goal g) async {
    final next = {...?_seen, '${g.id}'};
    await (await SharedPreferences.getInstance()).setStringList(_key, next.toList());
    if (mounted) setState(() => _seen = next);
  }

  @override
  Widget build(BuildContext context) {
    final seen = _seen;
    if (seen == null) return const SizedBox.shrink();
    final s = widget.s, d = s.data!;
    final list = freshReveals(d, seen);
    if (list.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, g) in list.indexed) ...[
          if (i > 0) const Divider(height: 24),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('🎉', style: TextStyle(fontSize: 30)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  g.personId == d.me.id ? 'Surpresa revelada!' : '${cap(d.person(g.personId!).name)} revelou uma surpresa!',
                  style: t.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  g.personId == d.me.id
                      ? '${d.partner == null ? 'A outra pessoa' : cap(d.partner!.name)} já pode ver "${g.name}".'
                      : 'O segredo era "${g.name}"${discreet.value ? '' : ', com ${money(s.goalCurrent(g))} guardados'}.',
                  style: t.bodyMedium,
                ),
                Text(dateBr(g.revealedAt!), style: t.bodySmall?.copyWith(color: muted)),
              ]),
            ),
          ]),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => _close(g), child: Text(g.personId == d.me.id ? 'Ok' : 'Que lindo 💜')),
          ),
        ],
      ]),
    );
  }
}

/// Perto do aniversário da outra pessoa ou do de namoro: sugere a meta (de presente, secreta; ou do casal).
class CoupleDatesCard extends StatefulWidget {
  final AppState s;
  const CoupleDatesCard(this.s, {super.key});
  @override
  State<CoupleDatesCard> createState() => _CoupleDatesCardState();
}

class _CoupleDatesCardState extends State<CoupleDatesCard> {
  static const _key = 'datas_dispensadas';
  Set<String>? _dismissed;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => mounted ? setState(() => _dismissed = (p.getStringList(_key) ?? const []).toSet()) : null);
  }

  Future<void> _dismiss(CoupleDate c) async {
    final next = {...?_dismissed, c.occasion};
    await (await SharedPreferences.getInstance()).setStringList(_key, next.toList());
    if (mounted) setState(() => _dismissed = next);
  }

  Future<void> _create(CoupleDate c) async {
    final s = widget.s, d = s.data!;
    final r = await showQuickGoalDialog(
      context,
      d.today,
      title: c.birthday ? 'Meta secreta de presente' : 'Meta para comemorar',
      name: c.birthday ? 'Presente para ${cap(d.person(c.personId!).name)}' : c.label,
      deadline: occasionDeadline(c, d.today),
      note: c.birthday
          ? '${cap(d.person(c.personId!).name)} só vê que existe uma surpresa, sem nome nem valor. No dia do aniversário, ela se revela sozinha.'
          : 'Meta do casal: os dois veem e guardam juntos.',
    );
    if (r == null) return;
    final err = await s.run((api) => api.saveGoal(
          name: r.name,
          icon: c.birthday ? 'redeem' : 'favorite',
          targetCents: r.cents,
          deadline: r.deadline,
          couple: !c.birthday,
          secret: c.birthday,
          occasion: c.occasion,
        ));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Meta criada 💜')));
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed == null) return const SizedBox.shrink();
    final d = widget.s.data!;
    final list = dateSuggestions(d, _dismissed!);
    if (list.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Datas do casal',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, c) in list.indexed) ...[
          if (i > 0) const Divider(height: 24),
          Text(
            '${c.birthday ? '🎂' : '💜'} ${c.label} ${_when(daysBetween(d.today, c.date))} (${dayMonthBr(c.date.substring(5))})',
            style: t.bodyLarge,
          ),
          const SizedBox(height: 4),
          Text(
            c.birthday ? 'Que tal uma meta secreta para o presente? Só você vê o que é, e ela se revela sozinha no dia.' : 'Que tal uma meta do casal para comemorar?',
            style: t.bodySmall?.copyWith(color: Palette.muted(context)),
          ),
          const SizedBox(height: 8),
          Row(children: [
            FilledButton.tonal(onPressed: () => _create(c), child: const Text('Criar meta')),
            const SizedBox(width: 8),
            TextButton(onPressed: () => _dismiss(c), child: const Text('Agora não')),
          ]),
        ],
      ]),
    );
  }

  static String _when(int days) => days == 0 ? 'é hoje' : days == 1 ? 'é amanhã' : 'em $days dias';
}

/// Nome, valor e prazo de uma meta nova, num diálogo curto (desejo que vira meta, data do casal).
Future<({String name, int cents, String? deadline})?> showQuickGoalDialog(
  BuildContext context,
  String today, {
  required String title,
  required String name,
  int? cents,
  String? deadline,
  String? note,
}) =>
    showDialog(context: context, builder: (_) => _QuickGoalDialog(today, title, name, cents, deadline, note));

class _QuickGoalDialog extends StatefulWidget {
  final String today, title, name;
  final int? cents;
  final String? deadline, note;
  const _QuickGoalDialog(this.today, this.title, this.name, this.cents, this.deadline, this.note);
  @override
  State<_QuickGoalDialog> createState() => _QuickGoalDialogState();
}

class _QuickGoalDialogState extends State<_QuickGoalDialog> {
  late final _name = TextEditingController(text: widget.name);
  late final _value = TextEditingController(text: widget.cents == null ? '' : '${(widget.cents! / 100).round()}');
  late String? _deadline = widget.deadline;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final month = widget.today.substring(0, 7);
    final months = [for (var k = 0; k <= 36; k++) addMonths(month, k)];
    if (_deadline != null && !months.contains(_deadline)) months.add(_deadline!);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'Nome da meta')),
          TextField(
            controller: _value,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Quanto guardar', prefixText: 'R\$ '),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: _deadline,
            decoration: const InputDecoration(labelText: 'Até quando'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Sem prazo')),
              for (final m in months) DropdownMenuItem<String?>(value: m, child: Text(deadlineBr(m))),
            ],
            onChanged: (v) => setState(() => _deadline = v),
          ),
          if (widget.note != null) ...[
            const SizedBox(height: 12),
            Text(widget.note!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Palette.muted(context))),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final c = parseCents(_value.text);
            if (_name.text.trim().isEmpty || c == null || c < 100) {
              setState(() => _error = 'Preencha o nome e o valor (a partir de R\$ 1).');
              return;
            }
            Navigator.pop(context, (name: _name.text.trim(), cents: c, deadline: _deadline));
          },
          child: const Text('Criar meta'),
        ),
      ],
    );
  }
}

/// Depois de quantos dias o preço anotado num desejo pede para ser conferido (ideia 140).
const stalePriceDays = 60;

/// Há quantos dias o preço do desejo foi anotado ou conferido, se já passou de [stalePriceDays]; senão null.
int? stalePriceAge(Wish w, String today) {
  final day = w.priceDate;
  if (day == null) return null;
  final n = daysBetween(day, today);
  return n > stalePriceDays ? n : null;
}

/// "2 meses", "1 ano"...
String ageText(int days) {
  final months = days ~/ 30;
  if (months < 12) return months <= 1 ? '1 mês' : '$months meses';
  final years = months ~/ 12;
  return years == 1 ? '1 ano' : '$years anos';
}

/// Lista de desejos do casal: cada um anota o que sonha; com as duas curtidas, vira meta com um toque.
class WishesCard extends StatelessWidget {
  final AppState s;
  const WishesCard(this.s, {super.key});

  /// Primeiro os que os dois curtiram e ainda não viraram meta, depois os outros; os que viraram meta no fim.
  static List<Wish> ordered(AppData d) {
    final ids = d.people.map((p) => p.id).toSet();
    bool both(Wish w) => ids.length > 1 && ids.every(w.likedBy);
    int rank(Wish w) => w.goalId != null ? 2 : both(w) ? 0 : 1;
    return [...d.wishes]..sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : b.id - a.id);
  }

  Future<void> _edit(BuildContext context, Wish? w) async {
    final r = await showDialog<({String title, int? cents, String? link})>(context: context, builder: (_) => _WishDialog(w));
    if (r == null) return;
    final err = await s.run((api) => w == null
        ? api.addWish(r.title, priceCents: r.cents, link: r.link)
        : api.editWish(w.id, title: r.title, priceCents: r.cents, link: r.link));
    if (err != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  Future<void> _toGoal(BuildContext context, Wish w) async {
    final d = s.data!;
    final r = await showQuickGoalDialog(context, d.today,
        title: 'Virar meta do casal', name: w.title, cents: w.priceCents, deadline: addMonths(d.today.substring(0, 7), 12));
    if (r == null) return;
    final err = await s.run((api) async {
      final id = await api.saveGoal(name: r.name, icon: 'celebration', targetCents: r.cents, deadline: r.deadline, couple: true);
      if (id != null) await api.linkWish(w.id, id);
    });
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Virou meta! 🎉')));
  }

  /// Confere o preço de um desejo; se ele já virou meta e o preço mudou, oferece levar o valor novo para a meta.
  Future<void> _checkPrice(BuildContext context, Wish w, Goal? goal) async {
    final cents = await showDialog<int>(context: context, builder: (_) => _PriceCheckDialog(w, onOpen: w.link == null ? null : () => _open(context, w.link!)));
    if (cents == null) return;
    final err = await s.run((api) => api.checkWishPrice(w.id, cents));
    if (!context.mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    if (goal == null || goal.currency != 'BRL' || goal.targetCents == cents || cents == w.priceCents) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Preço conferido.')));
      return;
    }
    final update = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Atualizar a meta?'),
        content: Text('"${goal.name}" está com ${money(goal.targetCents / 100)}. Passar para ${money(cents / 100)}, o preço de hoje?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Deixar como está')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Atualizar')),
        ],
      ),
    );
    if (update != true) return;
    final err2 = await s.run((api) => api.saveGoal(
          id: goal.id,
          name: goal.name,
          icon: goal.icon,
          targetCents: cents,
          deadline: goal.deadline,
          couple: goal.isCouple,
          currency: goal.currency,
          budget: goal.budget?.toJson(),
          tripDate: goal.tripDate,
        ));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err2 ?? 'Meta atualizada.')));
  }

  Future<void> _open(BuildContext context, String link) async {
    if (await Native.openUrl(link)) return;
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copiado.')));
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final list = ordered(d);
    final goals = {for (final g in d.goals) g.id: g};
    return SectionCard(
      title: 'Lista de desejos',
      trailing: IconButton(tooltip: 'Novo desejo', icon: const Icon(Icons.add), onPressed: () => _edit(context, null)),
      child: list.isEmpty
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Anotem o que sonham fazer ou ter. Quando os dois curtem o mesmo desejo, ele vira meta com um toque.',
                  style: t.bodyMedium?.copyWith(color: muted)),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(onPressed: () => _edit(context, null), icon: const Icon(Icons.add), label: const Text('Anotar um desejo')),
            ])
          : Column(children: [
              for (final w in list) _wishRow(context, d, w, goals[w.goalId]),
            ]),
    );
  }

  Widget _wishRow(BuildContext context, AppData d, Wish w, Goal? goal) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final liked = w.likedBy(d.me.id);
    final both = d.people.length > 1 && d.people.every((p) => w.likedBy(p.id));
    final sub = [if (w.priceCents != null) money(w.priceCents! / 100), 'de ${w.createdBy == d.me.id ? 'você' : cap(d.person(w.createdBy).name)}'].join(' · ');
    final stale = stalePriceAge(w, d.today);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w.title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
              Text(sub, style: numStyle(t.bodySmall, weight: FontWeight.w400, color: muted)),
            ]),
          ),
          // quem curtiu: uma bolinha na cor de cada um
          for (final (i, p) in d.people.indexed)
            if (w.likedBy(p.id)) Padding(padding: const EdgeInsets.only(left: 2), child: PersonAvatar(p.name, Palette.person(context, i), size: 18)),
          if (goal == null)
            IconButton(
              tooltip: liked ? 'Tirar curtida' : 'Curtir',
              icon: Icon(liked ? Icons.favorite : Icons.favorite_border, color: liked ? Palette.loss(context) : muted),
              onPressed: () => s.run((api) => api.likeWish(w.id, !liked)),
            ),
          PopupMenuButton<String>(
            tooltip: 'Mais',
            onSelected: (v) => switch (v) {
              'link' => _open(context, w.link!),
              'editar' => _edit(context, w),
              _ => s.run((api) => api.deleteWish(w.id)),
            },
            itemBuilder: (_) => [
              if (w.link != null) const PopupMenuItem(value: 'link', child: Text('Abrir link')),
              const PopupMenuItem(value: 'editar', child: Text('Editar')),
              const PopupMenuItem(value: 'apagar', child: Text('Apagar')),
            ],
          ),
        ]),
        if (stale != null)
          Row(children: [
            Icon(Icons.schedule, size: 16, color: Palette.warn(context)),
            const SizedBox(width: 6),
            Expanded(child: Text('Preço de ${ageText(stale)} atrás', style: t.bodySmall?.copyWith(color: muted))),
            TextButton(onPressed: () => _checkPrice(context, w, goal), child: const Text('Conferir preço')),
          ]),
        if (goal != null)
          Text('✓ Virou a meta "${goal.name}"', style: t.bodySmall?.copyWith(color: Palette.gain(context), fontWeight: FontWeight.w600))
        else if (both)
          FilledButton.tonalIcon(onPressed: () => _toGoal(context, w), icon: const Icon(Icons.flag_outlined, size: 18), label: const Text('Os dois querem: virar meta'))
        else if (d.partner != null)
          Text(liked ? 'Esperando ${cap(d.partner!.name)} curtir' : 'Curta se você também quer', style: t.bodySmall?.copyWith(color: muted)),
      ]),
    );
  }
}

/// Confere o preço: abre o link, e "continua igual" ou o preço novo.
class _PriceCheckDialog extends StatefulWidget {
  final Wish w;
  final VoidCallback? onOpen;
  const _PriceCheckDialog(this.w, {this.onOpen});
  @override
  State<_PriceCheckDialog> createState() => _PriceCheckDialogState();
}

class _PriceCheckDialogState extends State<_PriceCheckDialog> {
  late final _price = TextEditingController(text: '${(widget.w.priceCents! / 100).round()}');
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    return AlertDialog(
      title: const Text('Conferir preço'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('"${w.title}" estava ${money(w.priceCents! / 100)} em ${dateBr(w.priceDate!)}.'),
        if (widget.onOpen != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: widget.onOpen, icon: const Icon(Icons.open_in_new, size: 18), label: const Text('Abrir link'))),
        const SizedBox(height: 8),
        TextField(
          controller: _price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Preço de hoje', prefixText: 'R\$ '),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      ]),
      // sem "Cancelar": tocar fora fecha; assim os dois botões cabem numa linha no celular
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, w.priceCents), child: const Text('Continua igual')),
        FilledButton(
          onPressed: () {
            final c = parseCents(_price.text);
            if (c == null || c < 100) return setState(() => _error = 'Preço a partir de R\$ 1.');
            Navigator.pop(context, c);
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

class _WishDialog extends StatefulWidget {
  final Wish? w;
  const _WishDialog(this.w);
  @override
  State<_WishDialog> createState() => _WishDialogState();
}

class _WishDialogState extends State<_WishDialog> {
  late final _title = TextEditingController(text: widget.w?.title ?? '');
  late final _price = TextEditingController(text: widget.w?.priceCents == null ? '' : '${(widget.w!.priceCents! / 100).round()}');
  late final _link = TextEditingController(text: widget.w?.link ?? '');
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _price.dispose();
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.w == null ? 'Novo desejo' : 'Editar desejo'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _title,
            maxLength: 60,
            autofocus: widget.w == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'O que vocês sonham?', hintText: 'Ex.: show juntos, sofá novo'),
          ),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Quanto custa (opcional)', prefixText: 'R\$ '),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _link,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Link (opcional)', hintText: 'https://'),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final title = _title.text.trim();
            final cents = _price.text.trim().isEmpty ? null : parseCents(_price.text);
            var link = _link.text.trim();
            if (link.isNotEmpty && !link.contains('://')) link = 'https://$link';
            if (title.isEmpty) return setState(() => _error = 'Escreva o desejo.');
            if (_price.text.trim().isNotEmpty && (cents == null || cents < 100)) return setState(() => _error = 'Preço a partir de R\$ 1, ou deixe em branco.');
            if (link.isNotEmpty && !RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(link)) return setState(() => _error = 'Link inválido.');
            Navigator.pop(context, (title: title, cents: cents, link: link.isEmpty ? null : link));
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
