// Cartões da aba Metas para os dois: surpresa a caminho (meta secreta, ideia 135), datas do casal (ideia 137) e a
// lista de desejos (ideia 129).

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
      note: c.birthday ? '${cap(d.person(c.personId!).name)} só vê que existe uma surpresa, sem nome nem valor.' : 'Meta do casal: os dois veem e guardam juntos.',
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
            c.birthday ? 'Que tal uma meta secreta para o presente? Fica só no seu celular até você revelar.' : 'Que tal uma meta do casal para comemorar?',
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
