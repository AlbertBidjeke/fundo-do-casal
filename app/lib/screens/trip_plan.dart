// Tela da viagem: checklist com prazos e plano de compra de moeda.

import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../currency.dart';
import '../format.dart';
import '../help.dart';
import '../model.dart';
import '../plan.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'trip_page.dart';

bool _canEdit(AppData d, Goal g) => g.isCouple || g.personId == d.me.id;

/// "2026-12-10 02:17:54" (UTC, do servidor) -> "09/12" no fuso do celular.
String _doneDay(String utc) {
  final t = DateTime.tryParse('${utc.replaceFirst(' ', 'T')}Z')?.toLocal();
  return t == null ? '' : '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';
}

/* ------------------------------------------------------------ checklist */

class ChecklistCard extends StatelessWidget {
  final AppState s;
  final Goal g;
  const ChecklistCard(this.s, this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final items = d.checklist.where((c) => c.goalId == g.id).toList()
      ..sort((a, b) {
        if (a.done != b.done) return a.done ? 1 : -1;
        final c = (a.deadline ?? '9999').compareTo(b.deadline ?? '9999');
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    final done = items.where((c) => c.done).length;
    final canEdit = _canEdit(d, g);
    return SectionCard(
      title: 'Checklist',
      trailing: items.isEmpty
          ? null
          : Text('$done de ${items.length}', style: numStyle(t.titleSmall, color: done == items.length ? Palette.gain(context) : muted)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (items.isEmpty) ...[
          Text('O que precisa ficar pronto antes de viajar. O celular avisa 3 dias antes de cada prazo.', style: t.bodyMedium?.copyWith(color: muted)),
          if (canEdit) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () => _addSuggested(context),
              icon: const Icon(Icons.playlist_add),
              label: const Text('Usar a lista sugerida'),
            ),
          ],
        ] else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: done / items.length, minHeight: 6, color: Palette.gain(context), backgroundColor: Palette.soft(context)),
          ),
          const SizedBox(height: 6),
          for (final c in items) _ChecklistTile(s, g, c, canEdit, key: ValueKey('chk-${c.id}-${c.done}')),
        ],
        if (canEdit)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(onPressed: () => showChecklistEditor(context, s, g, null), icon: const Icon(Icons.add), label: const Text('Adicionar item')),
          ),
      ]),
    );
  }

  Future<void> _addSuggested(BuildContext context) async {
    final items = suggestedChecklist(g, s.data!.today);
    final err = await s.run((api) => api.addChecklist(g.id, items));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(err ?? (g.tripDate == null ? '${items.length} itens adicionados. Com a data da ida, eles ganham prazos.' : '${items.length} itens adicionados, com prazos pela data da ida.')),
      ));
    }
  }
}

class _ChecklistTile extends StatefulWidget {
  final AppState s;
  final Goal g;
  final ChecklistItem c;
  final bool canEdit;
  const _ChecklistTile(this.s, this.g, this.c, this.canEdit, {super.key});
  @override
  State<_ChecklistTile> createState() => _ChecklistTileState();
}

class _ChecklistTileState extends State<_ChecklistTile> {
  bool? _pending; // marcado na tela enquanto o servidor confirma

  Future<void> _toggle(bool v) async {
    setState(() => _pending = v);
    final err = await widget.s.run((api) => api.updateChecklist(widget.c.id, done: v));
    if (!mounted) return;
    if (err != null) {
      setState(() => _pending = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c, d = widget.s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final done = _pending ?? c.done;
    String? sub;
    Color? subColor;
    if (c.done && c.doneBy != null) {
      sub = 'feito por ${cap(d.person(c.doneBy!).name)}${c.doneAt == null ? '' : ' · ${_doneDay(c.doneAt!)}'}';
    } else if (!done && c.deadline != null) {
      final n = daysBetween(d.today, c.deadline!);
      sub = 'até ${dateBr(c.deadline!)} · ${n < 0 ? 'atrasado' : n == 0 ? 'é hoje' : n == 1 ? 'falta 1 dia' : 'faltam $n dias'}';
      subColor = n < 0 ? Theme.of(context).colorScheme.error : n <= 7 ? Palette.warn(context) : null;
    }
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: widget.canEdit ? () => showChecklistEditor(context, widget.s, widget.g, c) : null,
      child: Row(children: [
        Checkbox(value: done, onChanged: widget.canEdit && _pending == null ? (v) => _toggle(v ?? false) : null),
        const SizedBox(width: 4),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.item,
                  style: t.bodyMedium?.copyWith(
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: done ? muted : null,
                  )),
              if (sub != null) Text(sub, style: t.bodySmall?.copyWith(color: subColor ?? muted)),
            ]),
          ),
        ),
      ]),
    );
  }
}

Future<void> showChecklistEditor(BuildContext context, AppState s, Goal g, ChecklistItem? c) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ChecklistEditor(s, g, c),
    );

class _ChecklistEditor extends StatefulWidget {
  final AppState s;
  final Goal g;
  final ChecklistItem? c;
  const _ChecklistEditor(this.s, this.g, this.c);
  @override
  State<_ChecklistEditor> createState() => _ChecklistEditorState();
}

class _ChecklistEditorState extends State<_ChecklistEditor> {
  late final _item = TextEditingController(text: widget.c?.item ?? '');
  late String? _deadline = widget.c?.deadline;
  bool _busy = false;
  String? _error;

  Future<void> _done(Future<String?> f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final e = await f;
    if (!mounted) return;
    if (e != null) {
      setState(() {
        _busy = false;
        _error = e;
      });
    } else {
      Navigator.pop(context);
    }
  }

  void _save() {
    final text = _item.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Escreva o que precisa ser feito.');
      return;
    }
    final c = widget.c;
    _done(widget.s.run((api) => c == null
        ? api.addChecklist(widget.g.id, [(text, _deadline)])
        : api.updateChecklist(c.id, item: text, deadline: _deadline, clearDeadline: _deadline == null)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final today = parseIso(widget.s.data!.today);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.c == null ? 'Novo item' : 'Editar item', style: t.headlineSmall),
          const SizedBox(height: 16),
          TextField(
            controller: _item,
            autofocus: widget.c == null,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'O que fazer', hintText: 'Ex.: Reservar o carro'),
          ),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _deadline == null || parseIso(_deadline!).isBefore(today) ? today : parseIso(_deadline!),
                    firstDate: today,
                    lastDate: DateTime.utc(today.year + 3),
                  );
                  if (picked != null) setState(() => _deadline = isoDate(picked));
                },
                icon: const Icon(Icons.event_outlined),
                label: Text(_deadline == null ? 'Prazo (opcional)' : 'Até ${dateBr(_deadline!)}'),
              ),
            ),
            if (_deadline != null) IconButton(tooltip: 'Tirar prazo', onPressed: () => setState(() => _deadline = null), icon: const Icon(Icons.close)),
          ]),
          if (_deadline != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('O celular avisa 3 dias antes.', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
            ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Salvando…' : 'Salvar')),
          if (widget.c != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: _busy ? null : () => _done(widget.s.run((api) => api.deleteChecklist(widget.c!.id))),
              child: const Text('Apagar item'),
            ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      ),
    );
  }
}

/* ------------------------------------------------------------ plano de câmbio */

/// Moeda sugerida para o plano: a da viagem (ou dólar, se ela perde valor rápido; ou se a meta é em reais).
String _suggestedCurrency(Goal g) => planCurrencyOf(g.currency == 'BRL' ? 'USD' : g.currency);

class CurrencyPlanCard extends StatelessWidget {
  final AppState s;
  final Goal g;
  const CurrencyPlanCard(this.s, this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final canEdit = _canEdit(d, g);
    final plan = g.currencyPlan;
    if (plan == null) {
      if (!canEdit) return const SizedBox.shrink();
      final name = currencyOf(_suggestedCurrency(g))?.name.toLowerCase() ?? 'moeda';
      return SectionCard(
        title: 'Plano de câmbio',
        trailing: const HelpButton(Topic.planoCambio),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Comprar $name aos poucos, um pouco por mês, em vez de depender da cotação de um dia só. O celular lembra no dia escolhido.',
              style: t.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: () => showCurrencyPlanEditor(context, s, g),
            icon: const Icon(Icons.event_repeat),
            label: const Text('Montar plano'),
          ),
        ]),
      );
    }
    final st = planStatus(g, plan, d.purchases, d.today);
    final code = plan.currency;
    final rate = s.rate(code);
    final cur = d.today.substring(0, 7);
    String c(double v) => discreet.value ? '$code ••••' : inCurrency(v, code);
    String brl(double v) => rate == null ? '' : ' (≈ ${money(v * rate)} hoje)';
    final next = st.months.where((m) => m.compareTo(cur) > 0).firstOrNull;
    final gain = Palette.gain(context);
    final (IconData icon, String text, Color? color) = st.complete
        ? (Icons.check_circle_outline, 'Plano completo: ${c(st.bought)} comprados.', gain)
        : switch (st.phase) {
            PlanPhase.before => (Icons.event_outlined, 'Começa em ${monthName('${plan.from}-01')}: ${c(st.perMonth)} por mês${brl(st.perMonth)}.', null),
            PlanPhase.during when st.thisMonthTodo > 0 => (
                Icons.shopping_cart_outlined,
                'Este mês: comprar ${c(st.thisMonthTodo)}${brl(st.thisMonthTodo)}.'
                    '${next == null ? '' : ' Depois, ${c(st.perMonth)} por mês até ${deadlineBr(plan.to)}.'}',
                Palette.gold(context),
              ),
            PlanPhase.during => (
                Icons.check,
                next == null ? 'Compra deste mês feita. Era o último mês do plano.' : 'Compra deste mês feita. Próxima: ${c(st.perMonth)} em ${monthName('$next-01')}.',
                gain,
              ),
            PlanPhase.after => (Icons.info_outline, 'O plano terminou e faltam ${c(st.remaining)}. Ajuste as datas para continuar.', Palette.warn(context)),
          };
    return SectionCard(
      title: 'Plano de câmbio',
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        const HelpButton(Topic.planoCambio),
        if (canEdit)
          IconButton(
            tooltip: 'Editar plano',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => showCurrencyPlanEditor(context, s, g),
          ),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${currencyOf(code)?.flag ?? ''} ${c(plan.total)} de ${deadlineBr(plan.from)} a ${deadlineBr(plan.to)} · lembrete dia ${plan.day}',
            style: t.bodySmall?.copyWith(color: muted)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Text('Comprado: ${c(st.bought)}', style: numStyle(t.titleSmall))),
          Text(pct(st.progress), style: numStyle(t.titleSmall, color: gain)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: st.progress, minHeight: 8, color: gain, backgroundColor: Palette.soft(context)),
        ),
        if (st.bought > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Preço médio R\$ ${rateText(st.avgRate)}${rate == null ? '' : ' · hoje R\$ ${rateText(rate)}'}',
              style: t.bodySmall?.copyWith(color: muted),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in st.months) _MonthChip(m, (st.byMonth[m] ?? 0) > 0, current: m == cur, past: m.compareTo(cur) < 0),
        ]),
        const SizedBox(height: 12),
        InfoBox(
          icon,
          text,
          color: color,
          action: canEdit && !st.complete
              ? TextButton.icon(
                  onPressed: () => showPurchaseEditor(context, s, g, null, item: 'moeda', currency: code),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Registrar compra de moeda'),
                )
              : null,
        ),
      ]),
    );
  }
}

class _MonthChip extends StatelessWidget {
  final String month;
  final bool bought, current, past;
  const _MonthChip(this.month, this.bought, {required this.current, required this.past});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final gain = Palette.gain(context);
    final missed = past && !bought;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bought ? gain.withValues(alpha: 0.14) : Palette.soft(context),
        borderRadius: BorderRadius.circular(99),
        border: current ? Border.all(color: Theme.of(context).colorScheme.primary, width: 1.5) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (bought) ...[Icon(Icons.check, size: 14, color: gain), const SizedBox(width: 4)],
        Text(monthShort('$month-01'),
            style: t.labelMedium?.copyWith(color: bought ? gain : missed ? Palette.muted(context) : null, fontWeight: current ? FontWeight.w700 : null)),
      ]),
    );
  }
}

Future<void> showCurrencyPlanEditor(BuildContext context, AppState s, Goal g) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CurrencyPlanEditor(s, g),
    );

class _CurrencyPlanEditor extends StatefulWidget {
  final AppState s;
  final Goal g;
  const _CurrencyPlanEditor(this.s, this.g);
  @override
  State<_CurrencyPlanEditor> createState() => _CurrencyPlanEditorState();
}

class _CurrencyPlanEditorState extends State<_CurrencyPlanEditor> {
  AppData get d => widget.s.data!;
  CurrencyPlan? get _plan => widget.g.currencyPlan;
  late String _currency = _plan?.currency ?? _suggestedCurrency(widget.g);
  late final _total = TextEditingController(text: _plan == null ? _fmt(_suggestion(_currency)) : _fmt(_plan!.total));
  late String _from = _plan?.from ?? d.today.substring(0, 7);
  late String _to = _plan?.to ?? _defaultTo();
  late int _day = _plan?.day ?? 10;
  bool _busy = false;
  String? _error;

  static String _fmt(double v) => v <= 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll('.', ','));

  /// Mês antes da viagem (ou o prazo da meta), nunca antes deste mês.
  String _defaultTo() {
    final cur = d.today.substring(0, 7);
    // viagem sem data nem prazo: daqui a um ano
    final trip = widget.g.tripDate?.substring(0, 7) ?? widget.g.deadline ?? '${int.parse(cur.substring(0, 4)) + 1}${cur.substring(4)}';
    final before = monthsBetween(cur, trip);
    return before.length >= 2 ? before[before.length - 2] : cur;
  }

  /// Sugestão pelo orçamento: comida e passeios no destino (com a folga), na moeda do plano. 0 sem orçamento.
  double _suggestion(String code) {
    final g = widget.g, b = g.budget;
    if (b == null) return 0;
    final inGoal = (b.foodTotal + b.toursTotal) * (1 + b.margin / 100);
    final rg = widget.s.rate(g.currency), rp = widget.s.rate(code);
    if (inGoal <= 0 || rg == null || rp == null || rp <= 0) return 0;
    final v = g.currency == code ? inGoal : inGoal * rg / rp;
    final step = v >= 100000 ? 1000 : v >= 1000 ? 100 : 10;
    return (v / step).ceil() * step.toDouble();
  }

  double get _value => (parseCents(_total.text) ?? 0) / 100;

  Future<void> _save({bool remove = false}) async {
    if (!remove && _value <= 0) {
      setState(() => _error = 'Informe quanto quer comprar no total.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final plan = remove ? null : CurrencyPlan(_currency, _value, _from, _to, _day);
    final e = await widget.s.run((api) => api.saveCurrencyPlan(widget.g.id, plan));
    if (!mounted) return;
    if (e != null) {
      setState(() {
        _busy = false;
        _error = e;
      });
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final cur = d.today.substring(0, 7);
    final starts = {if (_plan != null && _plan!.from.compareTo(cur) < 0) _plan!.from, ...monthsBetween(cur, _addMonths(cur, 24))}.toList();
    if (!starts.contains(_from)) starts.insert(0, _from);
    final ends = monthsBetween(_from, _addMonths(_from, 35));
    if (!ends.contains(_to)) _to = ends.first;
    final preview = _value > 0 ? planStatus(widget.g, CurrencyPlan(_currency, _value, _from, _to, _day), d.purchases, d.today) : null;
    final rate = widget.s.rate(_currency);
    final suggestion = _suggestion(_currency);
    String c(double v) => inCurrency(v, _currency);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_plan == null ? 'Plano de câmbio' : 'Editar plano', style: t.headlineSmall),
            const SizedBox(height: 4),
            Text(widget.g.name, style: t.bodyMedium?.copyWith(color: muted)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _total,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Quanto comprar no total', prefixText: '$_currency '),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: const InputDecoration(labelText: 'Moeda'),
                  items: [for (final x in currencies) DropdownMenuItem(value: x.code, child: Text('${x.flag} ${x.code}'))],
                  onChanged: (v) => setState(() => _currency = v!),
                ),
              ),
            ]),
            if (suggestion > 0 && (suggestion - _value).abs() >= 1)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _total.text = _fmt(suggestion)),
                  child: Text('Usar ${c(suggestion)} (comida e passeios do orçamento)'),
                ),
              ),
            if (isUnstable(widget.g.currency) && _currency == widget.g.currency)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: InfoBox(Icons.warning_amber_outlined, '${unstableReason(_currency)}: guardar dólar e trocar lá costuma render mais.', color: Palette.warn(context)),
              ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _from,
                  decoration: const InputDecoration(labelText: 'De'),
                  items: [for (final m in starts) DropdownMenuItem(value: m, child: Text(deadlineBr(m)))],
                  onChanged: (v) => setState(() => _from = v!),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('ate-$_from'),
                  initialValue: _to,
                  decoration: const InputDecoration(labelText: 'Até'),
                  items: [for (final m in ends) DropdownMenuItem(value: m, child: Text(deadlineBr(m)))],
                  onChanged: (v) => setState(() => _to = v!),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _day,
              decoration: const InputDecoration(labelText: 'Lembrete no dia (às 10h)'),
              items: [for (var x = 1; x <= 28; x++) DropdownMenuItem(value: x, child: Text('Dia $x'))],
              onChanged: (v) => setState(() => _day = v!),
            ),
            if (preview != null) ...[
              const SizedBox(height: 12),
              InfoBox(
                Icons.calculate_outlined,
                preview.complete
                    ? 'Vocês já compraram ${c(preview.bought)}: o plano está completo.'
                    : '${preview.months.length} ${preview.months.length == 1 ? 'mês' : 'meses'}: cerca de ${c(preview.perMonth)} por mês'
                        '${rate == null ? '' : ' (≈ ${money(preview.perMonth * rate)} hoje)'}'
                        '${preview.bought > 0 ? '. Já comprado: ${c(preview.bought)}.' : '.'}',
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Salvando…' : 'Salvar plano')),
            if (_plan != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                onPressed: _busy ? null : () => _save(remove: true),
                child: const Text('Remover plano'),
              ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
        ),
      ),
    );
  }

  static String _addMonths(String ym, int n) {
    final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7)) - 1 + n;
    return '${(y + m ~/ 12).toString().padLeft(4, '0')}-${(m % 12 + 1).toString().padLeft(2, '0')}';
  }
}
