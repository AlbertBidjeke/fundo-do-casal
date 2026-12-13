// Ajustes "Vocês dois" (ideias 136 e 137): a cor de cada um, o apelido carinhoso da outra pessoa, o aniversário e o
// começo do namoro. Cada mudança salva na hora.

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../calc.dart';
import '../native.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// "29 de fevereiro" a partir de "02-29".
String dayMonthBr(String mmdd) => '${int.parse(mmdd.substring(3, 5))} de ${monthName('2024-$mmdd')}';

class CoupleProfileCard extends StatefulWidget {
  final AppState s;
  const CoupleProfileCard(this.s, {super.key});
  @override
  State<CoupleProfileCard> createState() => _CoupleProfileCardState();
}

class _CoupleProfileCardState extends State<CoupleProfileCard> {
  late final _nick = TextEditingController(text: widget.s.data!.partner?.nickname ?? '');
  bool _busy = false;
  bool? _news; // avisos do celular quando a outra pessoa guarda dinheiro ou manda carinho

  @override
  void initState() {
    super.initState();
    widget.s.partnerNewsOn().then((v) => mounted ? setState(() => _news = v) : null);
  }

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _do(Future<void> Function(Api api) f, String ok) async {
    setState(() => _busy = true);
    final err = await widget.s.run((api) => f(api));
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? ok)));
  }

  Future<void> _pickBirthday(String? now) async {
    final r = await showDialog<String>(context: context, builder: (_) => _DayMonthDialog(now));
    if (r == null) return;
    await _do((api) => api.setBirthday(r.isEmpty ? null : r), r.isEmpty ? 'Aniversário apagado.' : 'Aniversário salvo: ${dayMonthBr(r)}.');
  }

  Future<void> _pickDating(String? now) async {
    final today = DateTime.parse(widget.s.data!.today);
    final d = await showDatePicker(
      context: context,
      initialDate: now != null ? DateTime.parse(now) : DateTime(today.year - 1, today.month, today.day),
      firstDate: DateTime(1980),
      lastDate: today,
      helpText: 'Começo do namoro',
    );
    if (d == null) return;
    final iso = isoDate(d);
    await _do((api) => api.setDatingStart(iso), 'Salvo: namoro desde ${dateBr(iso)}.');
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final partner = d.partner;
    final keys = personColorKeys([for (final p in d.people) p.color]);
    final myIdx = d.people.indexWhere((p) => p.id == d.me.id);
    final mine = myIdx < 0 ? null : keys[myIdx];
    final taken = {for (final (i, k) in keys.indexed) if (i != myIdx) k};
    final dating = d.config['namoro'];
    return SectionCard(
      title: 'Vocês dois',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Sua cor', style: t.labelLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final e in personColors.entries)
            Tooltip(
              message: taken.contains(e.key) ? '${e.value.label} · de ${cap(partner?.name ?? 'outra pessoa')}' : e.value.label,
              child: InkResponse(
                onTap: _busy || taken.contains(e.key) || e.key == mine ? null : () => _do((api) => api.setColor(e.key), 'Cor trocada: ${e.value.label.toLowerCase()}.'),
                radius: 24,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (isDark(context) ? e.value.dark : e.value.light).withValues(alpha: taken.contains(e.key) ? 0.25 : 1),
                    border: e.key == mine ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3) : null,
                  ),
                  child: e.key == mine
                      ? const Icon(Icons.check, color: Colors.white, size: 20)
                      : taken.contains(e.key)
                      ? Center(child: Text((partner?.name ?? '?').characters.first.toUpperCase(), style: TextStyle(color: muted, fontWeight: FontWeight.w700)))
                      : null,
                ),
              ),
            ),
        ]),
        if (partner != null) ...[
          const SizedBox(height: 20),
          TextField(
            controller: _nick,
            maxLength: 24,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Apelido para ${cap(partner.realName)}',
              helperText: 'Aparece no lugar do nome, para os dois. Vazio volta para o nome.',
              suffixIcon: IconButton(
                tooltip: 'Salvar apelido',
                icon: const Icon(Icons.check),
                onPressed: _busy
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        final v = _nick.text.trim();
                        _do((api) => api.setNickname(partner.id, v.isEmpty ? null : v), v.isEmpty ? 'Apelido apagado.' : 'Apelido salvo: $v.');
                      },
              ),
            ),
          ),
          if (d.me.nickname != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${cap(partner.name)} chama você de "${d.me.nickname}" 💜', style: t.bodySmall?.copyWith(color: muted)),
            ),
        ],
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.cake_outlined),
          title: const Text('Seu aniversário'),
          subtitle: Text(d.me.birthday == null ? 'Não informado' : dayMonthBr(d.me.birthday!)),
          trailing: const Icon(Icons.chevron_right),
          onTap: _busy ? null : () => _pickBirthday(d.me.birthday),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.favorite_outline),
          title: const Text('Começo do namoro'),
          subtitle: Text(dating == null ? 'Não informado' : dateBr(dating)),
          trailing: const Icon(Icons.chevron_right),
          onTap: _busy ? null : () => _pickDating(dating),
        ),
        if (Native.available && partner != null && _news != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _news!,
            onChanged: (v) {
              setState(() => _news = v);
              widget.s.setPartnerNews(v);
            },
            title: Text('Avisar quando ${cap(partner.name)} guardar dinheiro'),
            subtitle: const Text('E quando mandar carinho num aporte seu. Sem valores na notificação.'),
          ),
        Text(
          'Perto do aniversário de ${partner == null ? 'quem você ama' : cap(partner.name)} e do aniversário de namoro, o app sugere uma meta '
          'e o celular lembra 3 semanas antes, sem valores.',
          style: t.bodySmall?.copyWith(color: muted),
        ),
        if (_busy) const LinearProgressIndicator(),
      ]),
    );
  }
}

/// Escolhe dia e mês (sem ano). Devolve "MM-DD", "" para apagar, ou null se cancelar.
class _DayMonthDialog extends StatefulWidget {
  final String? initial;
  const _DayMonthDialog(this.initial);
  @override
  State<_DayMonthDialog> createState() => _DayMonthDialogState();
}

class _DayMonthDialogState extends State<_DayMonthDialog> {
  late int _month = widget.initial == null ? 1 : int.parse(widget.initial!.substring(0, 2));
  late int _day = widget.initial == null ? 1 : int.parse(widget.initial!.substring(3, 5));

  static int _maxDay(int m) => DateTime.utc(2024, m + 1, 0).day; // 2024: fevereiro com 29

  @override
  Widget build(BuildContext context) {
    final max = _maxDay(_month);
    if (_day > max) _day = max;
    return AlertDialog(
      title: const Text('Seu aniversário'),
      content: Row(children: [
        Expanded(
          child: DropdownButtonFormField<int>(
            initialValue: _day,
            decoration: const InputDecoration(labelText: 'Dia'),
            items: [for (var i = 1; i <= max; i++) DropdownMenuItem(value: i, child: Text('$i'))],
            onChanged: (v) => setState(() => _day = v ?? _day),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: DropdownButtonFormField<int>(
            initialValue: _month,
            decoration: const InputDecoration(labelText: 'Mês'),
            items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(monthName('2024-${m.toString().padLeft(2, '0')}-01')))],
            onChanged: (v) => setState(() => _month = v ?? _month),
          ),
        ),
      ]),
      actions: [
        if (widget.initial != null) TextButton(onPressed: () => Navigator.pop(context, ''), child: const Text('Apagar')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(context, '${_month.toString().padLeft(2, '0')}-${_day.toString().padLeft(2, '0')}'),
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
