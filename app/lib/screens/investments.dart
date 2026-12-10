import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../currency.dart';
import '../chart.dart';
import '../format.dart';
import '../help.dart';
import '../investments.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

String _num(double v) {
  final s = v.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  return s.replaceAll('.', ',');
}

/// "110% do CDI · isento de IR · vence out/27".
String invDescription(Investment i) => [
      switch (i.kind) {
        'selic' => 'Rende a Selic',
        'cdi' => '${_num(i.rate ?? 100)}% do CDI',
        'pre' => '${_num(i.rate ?? 0)}% ao ano',
        'moeda' => currencyOf(i.currency ?? '')?.name ?? i.currency ?? 'Moeda',
        _ => 'Valor informado',
      },
      if (i.taxFree) 'isento de IR',
      if (i.maturity != null) 'vence ${monthShort(i.maturity!)}',
    ].join(' · ');

/// Como o app chega no valor de cada tipo (texto curto, sem promessa de rentabilidade).
String _howText(AppState s, Investment i) {
  final inv = s.investments!;
  switch (i.kind) {
    case 'selic':
      return 'Rende a Selic diária do Banco Central, como o Tesouro Reserva. O imposto segue a tabela regressiva.';
    case 'cdi':
      return 'O CDI acompanha a Selic (fica cerca de 0,1 ponto ao ano abaixo). '
          '${i.taxFree ? 'Isento de imposto de renda.' : 'O imposto segue a tabela regressiva.'}';
    case 'pre':
      return 'Taxa fixa, contada nos dias úteis. É o valor "na curva": vendendo antes do vencimento, '
          'o preço de mercado pode ser outro. ${i.taxFree ? 'Isento de imposto de renda.' : 'O imposto segue a tabela regressiva.'}';
    case 'moeda':
      final q = inv.quantityAt(i, s.data!.today), r = s.rate(i.currency ?? '');
      final qty = discreet.value ? '${i.currency} ••••' : inCurrency(q, i.currency ?? 'USD');
      return r == null
          ? '$qty guardados. Sem cotação agora: o valor mostrado é quanto custou.'
          : '$qty guardados × cotação de hoje (R\$ ${rateText(r)}). Sem estimativa de imposto.';
    default:
      final last = inv.lastValue(i);
      return last == null
          ? 'Para o que o app não calcula sozinho (ações, fundos, previdência, Tesouro IPCA+). Use "Atualizar valor" de vez em quando.'
          : 'Último valor informado em ${dateBr(last.date)}, mais o que entrou e menos o que saiu depois. Sem estimativa de imposto.';
  }
}

void openInvestment(BuildContext context, AppState s, Investment i) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => InvestmentPage(s, i.id)));

/// Cartão na tela de cada pessoa: os investimentos fora do Tesouro Reserva e o total somado.
class OtherInvestmentsCard extends StatelessWidget {
  final AppState s;
  final Person person;
  const OtherInvestmentsCard(this.s, this.person, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, inv = s.investments;
    if (inv == null) return const SizedBox.shrink();
    final mine = person.id == d.me.id;
    final list = inv.of(person.id);
    if (list.isEmpty && !mine) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final others = inv.totalAt(d.today, personId: person.id).gross;
    final fund = s.portfolio!.now(personId: person.id).gross;
    return SectionCard(
      title: 'Outros investimentos',
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        const HelpButton(Topic.outrosInvestimentos),
        if (mine)
          IconButton(
            tooltip: 'Adicionar investimento',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add),
            onPressed: () => showInvestmentEditor(context, s, null),
          ),
      ]),
      child: list.isEmpty
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Tem CDB, LCI, Tesouro Selic, prefixado ou dólar guardado? Cadastre para ver tudo somado.',
                  style: t.bodyMedium?.copyWith(color: muted)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => showInvestmentEditor(context, s, null),
                icon: const Icon(Icons.add),
                label: const Text('Adicionar investimento'),
              ),
            ])
          : Column(children: [
              for (final i in list) _InvTile(s, i),
              const Divider(height: 24),
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Tudo somado', style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                    Text('Tesouro Reserva ${money(fund)} + outros ${money(others)}', style: t.bodySmall?.copyWith(color: muted)),
                  ]),
                ),
                Text(money(fund + others), style: numStyle(t.titleMedium)),
              ]),
            ]),
    );
  }
}

class _InvTile extends StatelessWidget {
  final AppState s;
  final Investment i;
  const _InvTile(this.s, this.i);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = s.investments!.now(i);
    final goal = i.goalId == null ? null : s.data!.goals.where((g) => g.id == i.goalId).firstOrNull;
    final up = v.earnings >= 0;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => openInvestment(context, s, i),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(12)),
            child: i.kind == 'moeda' && currencyOf(i.currency ?? '') != null
                ? Text(currencyOf(i.currency!)!.flag, style: const TextStyle(fontSize: 20))
                : Icon(invKindIcons[i.kind] ?? Icons.savings_outlined, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.name, style: t.bodyLarge),
              Text([invDescription(i), if (goal != null) 'conta para ${goal.name}'].join(' · '),
                  style: t.bodySmall?.copyWith(color: Palette.muted(context))),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money(v.gross), style: numStyle(t.bodyLarge)),
            if (v.earnings.abs() >= 0.01)
              Text('${up ? '+' : '−'}${money(v.earnings.abs())}',
                  style: numStyle(t.bodySmall, weight: FontWeight.w500, color: up ? Palette.gain(context) : Palette.loss(context))),
          ]),
        ]),
      ),
    );
  }
}

/// Patrimônio do casal na tela "Casal": fundo + outros investimentos de cada um.
class WealthCard extends StatelessWidget {
  final AppState s;
  const WealthCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, inv = s.investments;
    if (inv == null || inv.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final fund = s.portfolio!.now().gross;
    final rows = <(String, double, Color)>[
      ('Fundo do casal (Tesouro Reserva)', fund, Theme.of(context).colorScheme.primary),
      for (var i = 0; i < d.people.length; i++)
        if (inv.of(d.people[i].id).isNotEmpty)
          ('Outros investimentos de ${cap(d.people[i].name)}', inv.totalAt(d.today, personId: d.people[i].id).gross, Palette.person(context, i)),
    ];
    final total = rows.fold(0.0, (a, r) => a + r.$2);
    return SectionCard(
      title: 'Patrimônio do casal',
      trailing: Text(money(total), style: numStyle(t.titleMedium)),
      child: Column(children: [
        if (total > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              for (final r in rows)
                if (r.$2 > 0)
                  Expanded(
                    flex: (r.$2 / total * 1000).round().clamp(1, 1000),
                    child: Container(
                      height: 10,
                      margin: EdgeInsets.only(right: r == rows.last ? 0 : 3),
                      decoration: BoxDecoration(color: r.$3, borderRadius: BorderRadius.circular(99)),
                    ),
                  ),
            ]),
          ),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: r.$3, shape: BoxShape.circle)),
              const SizedBox(width: 10),
              Expanded(child: Text(r.$1, style: t.bodyMedium)),
              Text(money(r.$2), style: numStyle(t.bodyMedium)),
            ]),
          ),
      ]),
    );
  }
}

/* ------------------------------------------------------------ tela do investimento */

class InvestmentPage extends StatefulWidget {
  final AppState s;
  final int id;
  const InvestmentPage(this.s, this.id, {super.key});
  @override
  State<InvestmentPage> createState() => _InvestmentPageState();
}

class _InvestmentPageState extends State<InvestmentPage> {
  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    s.addListener(_changed);
    discreet.addListener(_changed);
  }

  @override
  void dispose() {
    s.removeListener(_changed);
    discreet.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data, inv = s.investments;
    final i = d?.investments.where((x) => x.id == widget.id).firstOrNull;
    if (d == null || inv == null || i == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Investimento não encontrado.')));
    }
    final t = Theme.of(context).textTheme;
    final mine = i.personId == d.me.id;
    final idx = d.people.indexWhere((p) => p.id == i.personId).clamp(0, 99);
    final v = inv.now(i);
    final moves = inv.movesOf(i).reversed.toList();
    final months = inv.monthly(i);
    final goal = i.goalId == null ? null : d.goals.where((g) => g.id == i.goalId).firstOrNull;
    final owner = mine ? '' : ' · ${d.person(i.personId).name.toUpperCase()}';
    return Scaffold(
      appBar: AppBar(
        title: Text(i.name),
        actions: [
          if (mine) IconButton(tooltip: 'Editar investimento', onPressed: () => showInvestmentEditor(context, s, i), icon: const Icon(Icons.edit_outlined)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 32), children: [
          HeroCard(v, gradient: Palette.hero(idx), title: '${(invKinds[i.kind] ?? 'Investimento').toUpperCase()}$owner'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: InfoBox(Icons.calculate_outlined, [invDescription(i), if (goal != null) 'Conta para a meta ${goal.name}.', _howText(s, i)].join('\n')),
          ),
          if (mine)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.tonalIcon(
                  onPressed: () => showInvMoveEditor(context, s, i, 'aplicacao', null),
                  icon: const Icon(Icons.add),
                  label: const Text('Aplicar'),
                ),
                OutlinedButton.icon(
                  onPressed: () => showInvMoveEditor(context, s, i, 'resgate', null),
                  icon: const Icon(Icons.remove),
                  label: const Text('Resgatar'),
                ),
                if (i.kind == 'manual')
                  OutlinedButton.icon(
                    onPressed: () => showInvMoveEditor(context, s, i, 'valor', null),
                    icon: const Icon(Icons.update),
                    label: const Text('Atualizar valor'),
                  ),
              ]),
            ),
          if (months.length >= 2) SectionCard(title: 'Evolução', child: EvolutionChart(months, color: Palette.person(context, idx), marks: [for (final m in moves) if (m.type == 'resgate') ChartMark(m.date, 'Resgate')])),
          SectionCard(
            title: 'Registros',
            child: moves.isEmpty
                ? Text('Nenhum registro.', style: t.bodyMedium?.copyWith(color: Palette.muted(context)))
                : Column(children: [for (final m in moves) _moveTile(context, i, m, mine)]),
          ),
        ]),
      ),
    );
  }

  Widget _moveTile(BuildContext context, Investment i, InvMove m, bool mine) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final (icon, label) = switch (m.type) {
      'aplicacao' => (Icons.add_circle_outline, 'Aplicação'),
      'resgate' => (Icons.remove_circle_outline, 'Resgate'),
      _ => (Icons.update, 'Valor atualizado'),
    };
    final qty = m.quantity == null ? null : (discreet.value ? '${i.currency} ••••' : inCurrency(m.quantity!, i.currency ?? 'USD'));
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: mine ? () => showInvMoveEditor(context, s, i, m.type, m) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(icon, size: 22, color: m.type == 'aplicacao' ? Palette.gain(context) : muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: t.bodyLarge),
              Text([dateBr(m.date), ?qty].join(' · '), style: t.bodySmall?.copyWith(color: muted)),
            ]),
          ),
          Text(money(m.amount), style: numStyle(t.bodyLarge)),
        ]),
      ),
    );
  }
}

/* ------------------------------------------------------------ cadastrar / editar */

Future<void> showInvestmentEditor(BuildContext context, AppState s, Investment? i) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _InvestmentEditor(s, i),
    );

class _InvestmentEditor extends StatefulWidget {
  final AppState s;
  final Investment? i;
  const _InvestmentEditor(this.s, this.i);
  @override
  State<_InvestmentEditor> createState() => _InvestmentEditorState();
}

class _InvestmentEditorState extends State<_InvestmentEditor> {
  AppData get d => widget.s.data!;
  bool get _isNew => widget.i == null;
  late String _kind = widget.i?.kind ?? 'cdi';
  late final _name = TextEditingController(text: widget.i?.name ?? '');
  late final _rate = TextEditingController(text: widget.i?.rate == null ? '100' : _num(widget.i!.rate!));
  late bool _taxFree = widget.i?.taxFree ?? false;
  late String _currency = widget.i?.currency ?? 'USD';
  late String? _maturity = widget.i?.maturity;
  late int? _goalId = widget.i?.goalId;
  late String _date = d.today;
  final _value = TextEditingController();
  final _qty = TextEditingController();
  bool _busy = false;
  String? _error;

  static double? _parse(String s) {
    final t = s.replaceAll('%', '').replaceAll(' ', '').trim();
    if (t.isEmpty) return null;
    return double.tryParse(t.contains(',') ? t.replaceAll('.', '').replaceAll(',', '.') : t);
  }

  bool get _computed => _kind == 'selic' || _kind == 'cdi' || _kind == 'pre';

  String get _hint => switch (_kind) {
        'selic' => 'Ex.: Tesouro Selic 2029',
        'cdi' => 'Ex.: CDB Banco X, LCI Banco Y',
        'pre' => 'Ex.: Tesouro Prefixado 2029',
        'moeda' => 'Ex.: Dólares na Wise',
        _ => 'Ex.: Ações, fundo, previdência, IPCA+',
      };

  Future<void> _pickDate({required bool maturity}) async {
    final now = parseIso(d.today);
    final picked = await showDatePicker(
      context: context,
      initialDate: maturity ? (_maturity == null ? DateTime.utc(now.year + 2, now.month, now.day) : parseIso(_maturity!)) : parseIso(_date),
      firstDate: maturity ? now : (_computed ? parseIso(invFirstDay) : DateTime.utc(2000)),
      lastDate: maturity ? DateTime.utc(now.year + 40) : now,
    );
    if (picked == null) return;
    setState(() => maturity ? _maturity = isoDate(picked) : _date = isoDate(picked));
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final rate = _parse(_rate.text);
    final cents = parseCents(_value.text);
    final qty = _parse(_qty.text);
    String? err;
    if (name.isEmpty) {
      err = 'Dê um nome ao investimento.';
    } else if (_kind == 'cdi' && (rate == null || rate < 1 || rate > 300)) {
      err = 'Informe o % do CDI (ex.: 100 ou 110).';
    } else if (_kind == 'pre' && (rate == null || rate <= 0 || rate > 100)) {
      err = 'Informe a taxa ao ano (ex.: 12,5).';
    } else if (_isNew && (cents == null || cents <= 0)) {
      err = 'Informe quanto foi aplicado.';
    } else if (_isNew && _kind == 'moeda' && (qty == null || qty <= 0)) {
      err = 'Informe quanto recebeu na moeda.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'nome': name,
      'tipo': _kind,
      if (_kind == 'cdi' || _kind == 'pre') 'taxa': rate,
      'isento': (_kind == 'cdi' || _kind == 'pre') && _taxFree,
      if (_kind == 'moeda') 'moeda': _currency,
      'vencimento': _computed ? _maturity : null,
      'meta_id': _goalId,
      if (_isNew) 'primeira': {'data': _date, 'valor_centavos': cents, if (_kind == 'moeda') 'quantidade': qty},
    };
    final e = await widget.s.run((api) => api.saveInvestment(widget.i?.id, body));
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

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Apagar investimento?'),
        content: const Text('Ele e os registros dele saem do app. O dinheiro no banco não muda.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Apagar')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    final e = await widget.s.run((api) => api.deleteInvestment(widget.i!.id));
    if (!mounted) return;
    if (e != null) {
      setState(() {
        _busy = false;
        _error = e;
      });
    } else {
      // volta para a lista (a tela do investimento apagado também fecha)
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final goals = d.goals.where((g) => g.isCouple || g.personId == d.me.id).toList();
    if (_goalId != null && !goals.any((g) => g.id == _goalId)) _goalId = null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_isNew ? 'Novo investimento' : 'Editar investimento', style: t.headlineSmall),
            const SizedBox(height: 12),
            if (_isNew)
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in invKinds.entries)
                  ChoiceChip(
                    avatar: Icon(invKindIcons[e.key], size: 18),
                    label: Text(e.value),
                    selected: _kind == e.key,
                    onSelected: (_) => setState(() {
                      _kind = e.key;
                      if (_kind == 'pre' && _rate.text == '100') _rate.text = '';
                      if (_kind == 'cdi' && _rate.text.isEmpty) _rate.text = '100';
                    }),
                  ),
              ])
            else
              Text(invKinds[_kind] ?? '', style: t.labelLarge?.copyWith(color: Palette.muted(context))),
            const SizedBox(height: 16),
            TextField(controller: _name, maxLength: 40, decoration: InputDecoration(labelText: 'Nome', hintText: _hint)),
            if (_kind == 'cdi' || _kind == 'pre') ...[
              TextField(
                controller: _rate,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _kind == 'cdi' ? 'Quanto rende do CDI' : 'Taxa ao ano',
                  suffixText: _kind == 'cdi' ? '% do CDI' : '% ao ano',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Isento de imposto de renda'),
                subtitle: const Text('LCI e LCA não pagam IR'),
                value: _taxFree,
                onChanged: (v) => setState(() => _taxFree = v),
              ),
            ],
            if (_kind == 'moeda')
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'Moeda'),
                items: [for (final c in currencies) DropdownMenuItem(value: c.code, child: Text('${c.flag} ${c.code} · ${c.name}'))],
                onChanged: (v) => setState(() => _currency = v!),
              ),
            if (_computed) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(maturity: true),
                    icon: const Icon(Icons.event_outlined),
                    label: Text(_maturity == null ? 'Vencimento (opcional)' : 'Vence em ${dateBr(_maturity!)}'),
                  ),
                ),
                if (_maturity != null) IconButton(tooltip: 'Tirar vencimento', onPressed: () => setState(() => _maturity = null), icon: const Icon(Icons.close)),
              ]),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              initialValue: _goalId,
              decoration: const InputDecoration(labelText: 'Conta para uma meta?'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Não, só somar no patrimônio')),
                for (final g in goals) DropdownMenuItem(value: g.id, child: Text(g.name, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _goalId = v),
            ),
            if (_isNew) ...[
              const SizedBox(height: 20),
              Text('Primeira aplicação', style: t.titleSmall),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _value,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Valor aplicado', prefixText: 'R\$ '),
                  ),
                ),
                if (_kind == 'moeda') ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _qty,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: 'Quanto recebeu', prefixText: '$_currency '),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _pickDate(maturity: false),
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text('Aplicado em ${dateBr(_date)}'),
              ),
              if (_computed)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Aplicações a partir de 2026. Para algo mais antigo, registre o valor de hoje como aplicação de hoje.',
                      style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                ),
            ],
            const SizedBox(height: 12),
            InfoBox(
              Icons.info_outline,
              switch (_kind) {
                'selic' => 'O app corrige pela Selic diária do Banco Central, como faz com o Tesouro Reserva.',
                'cdi' => 'O CDI acompanha a Selic. 110% do CDI rende 10% a mais que o CDI. O app calcula o valor sozinho.',
                'pre' => 'Taxa fixa ao ano, contada nos dias úteis. O app mostra o valor na curva do título.',
                'moeda' => 'Vale a quantidade guardada × a cotação de hoje. Para dinheiro da viagem, use as compras da viagem.',
                _ => 'Para ações, fundos, previdência ou Tesouro IPCA+: o app não busca esses preços, então você atualiza o valor de vez em quando.',
              },
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Salvando…' : 'Salvar')),
            if (!_isNew)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                onPressed: _busy ? null : _delete,
                child: const Text('Apagar investimento'),
              ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------ aplicação, resgate, valor */

Future<void> showInvMoveEditor(BuildContext context, AppState s, Investment i, String type, InvMove? m) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _InvMoveEditor(s, i, type, m),
    );

class _InvMoveEditor extends StatefulWidget {
  final AppState s;
  final Investment i;
  final String type;
  final InvMove? m;
  const _InvMoveEditor(this.s, this.i, this.type, this.m);
  @override
  State<_InvMoveEditor> createState() => _InvMoveEditorState();
}

class _InvMoveEditorState extends State<_InvMoveEditor> {
  late String _type = widget.type;
  late String _date = widget.m?.date ?? widget.s.data!.today;
  late final _value = TextEditingController(text: widget.m == null ? '' : (widget.m!.cents / 100).toStringAsFixed(2).replaceAll('.', ','));
  late final _qty = TextEditingController(text: widget.m?.quantity == null ? '' : _num(widget.m!.quantity!));
  bool _busy = false;
  String? _error;

  bool get _isCash => widget.i.kind == 'moeda';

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
    final cents = parseCents(_value.text);
    final qtyText = _qty.text.trim();
    final qty = qtyText.isEmpty ? null : double.tryParse(qtyText.contains(',') ? qtyText.replaceAll('.', '').replaceAll(',', '.') : qtyText);
    if (cents == null || (_type != 'valor' && cents <= 0)) {
      setState(() => _error = 'Informe o valor.');
      return;
    }
    if (_isCash && _type != 'valor' && (qty == null || qty <= 0)) {
      setState(() => _error = 'Informe a quantidade na moeda.');
      return;
    }
    final body = {'tipo': _type, 'data': _date, 'valor_centavos': cents, if (_isCash) 'quantidade': qty};
    _done(widget.s.run((api) => api.saveInvMove(investmentId: widget.i.id, id: widget.m?.id, body: body)));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Apagar este registro?'),
        content: const Text('Ele sai dos cálculos do app. O dinheiro no banco não muda.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Apagar')),
        ],
      ),
    );
    if (ok == true) _done(widget.s.run((api) => api.deleteInvMove(widget.m!.id)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final today = parseIso(widget.s.data!.today);
    final computed = widget.i.computed;
    final title = widget.m != null
        ? 'Editar registro'
        : switch (_type) { 'aplicacao' => 'Nova aplicação', 'resgate' => 'Novo resgate', _ => 'Atualizar valor' };
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: t.headlineSmall),
          Text(widget.i.name, style: t.bodyMedium?.copyWith(color: Palette.muted(context))),
          const SizedBox(height: 16),
          if (_type != 'valor') ...[
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'aplicacao', icon: Icon(Icons.add), label: Text('Aplicação')),
                ButtonSegment(value: 'resgate', icon: Icon(Icons.remove), label: Text('Resgate')),
              ],
              selected: {_type},
              onSelectionChanged: (v) => setState(() => _type = v.first),
            ),
            const SizedBox(height: 12),
          ],
          Row(children: [
            Expanded(
              child: TextField(
                controller: _value,
                autofocus: widget.m == null,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: switch (_type) { 'aplicacao' => 'Valor aplicado', 'resgate' => 'Valor resgatado', _ => 'Quanto está valendo' },
                  prefixText: 'R\$ ',
                ),
              ),
            ),
            if (_isCash && _type != 'valor') ...[
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _qty,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: _type == 'aplicacao' ? 'Quanto recebeu' : 'Quanto vendeu', prefixText: '${widget.i.currency} '),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text('Data: ${dateBr(_date)}'),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: parseIso(_date),
                firstDate: computed ? parseIso(invFirstDay) : DateTime.utc(2000),
                lastDate: today,
              );
              if (picked != null) setState(() => _date = isoDate(picked));
            },
          ),
          if (_type == 'valor')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('O valor que aparece no app do banco ou da corretora nesta data.', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
            ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Salvando…' : 'Salvar')),
          if (widget.m != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: _busy ? null : _delete,
              child: const Text('Apagar registro'),
            ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      ),
    );
  }
}
