import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../budget.dart';
import '../calc.dart';
import '../currency.dart';
import '../format.dart';
import '../help.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../trip.dart';
import '../widgets.dart';
import 'trip_page.dart';

const goalIcons = <String, IconData>{
  'savings': Icons.savings_outlined,
  'flight': Icons.flight_takeoff,
  'home': Icons.home_outlined,
  'shield': Icons.shield_outlined,
  'favorite': Icons.favorite_outline,
  'car': Icons.directions_car_outlined,
  'school': Icons.school_outlined,
  'celebration': Icons.celebration_outlined,
};

/// Escolhe em que moeda a meta aparece (reais, dólar, a moeda da meta...). Só muda a tela, não a meta.
class CurrencyViewButton extends StatelessWidget {
  final AppState s;
  final Goal g;
  final bool compact;
  const CurrencyViewButton(this.s, this.g, {this.compact = false, super.key});

  @override
  Widget build(BuildContext context) {
    final view = s.viewOf(g);
    final options = <String>{g.currency, 'BRL', for (final c in currencies) c.code}.where((c) => s.rate(c) != null).toList();
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    return PopupMenuButton<String>(
      tooltip: 'Ver em outra moeda',
      initialValue: view,
      onSelected: (c) => s.setGoalView(g, c),
      itemBuilder: (_) => [
        for (final c in options)
          PopupMenuItem(
            value: c,
            child: Row(children: [
              Text(currencyOf(c)?.flag ?? '', style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 10),
              Text(c, style: t.labelLarge),
              const SizedBox(width: 8),
              Expanded(child: Text(c == g.currency ? 'moeda da meta' : currencyOf(c)?.name ?? '', style: t.bodySmall?.copyWith(color: muted), overflow: TextOverflow.ellipsis)),
            ]),
          ),
      ],
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 3 : 6),
        margin: compact ? EdgeInsets.zero : const EdgeInsets.only(right: 4),
        decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(currencyOf(view)?.flag ?? '', style: TextStyle(fontSize: compact ? 13 : 15)),
          const SizedBox(width: 4),
          Text(view, style: t.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
          Icon(Icons.arrow_drop_down, size: compact ? 16 : 18, color: muted),
        ]),
      ),
    );
  }
}

/// Atalho para a tela da viagem: compras feitas e dias que faltam.
class _TripButton extends StatelessWidget {
  final AppState s;
  final Goal g;
  const _TripButton(this.s, this.g);
  @override
  Widget build(BuildContext context) {
    final trip = TripStatus(s, g);
    final n = trip.purchases.length;
    final days = trip.daysLeft;
    final parts = [
      n == 0 ? 'Registrar compras' : n == 1 ? '1 compra' : '$n compras',
      if (days > 0) days == 1 ? 'falta 1 dia' : 'faltam $days dias',
      if (trip.deadlines.isNotEmpty) 'prazo de cancelamento',
    ];
    return FilledButton.tonalIcon(
      style: FilledButton.styleFrom(alignment: Alignment.centerLeft, minimumSize: const Size.fromHeight(44)),
      onPressed: () => openTrip(context, s, g),
      icon: const Icon(Icons.luggage_outlined, size: 20),
      label: Row(children: [
        Expanded(child: Text('Viagem · ${parts.join(' · ')}', overflow: TextOverflow.ellipsis)),
        const Icon(Icons.chevron_right, size: 20),
      ]),
    );
  }
}

String _statusText(GoalStatus s) => switch (s) {
  GoalStatus.noRitmo => 'No ritmo',
  GoalStatus.umPoucoAtras => 'Um pouco atrás',
  GoalStatus.precisaReforcar => 'Precisa reforçar',
  GoalStatus.concluida => 'Concluída!',
};

/// Data (AAAA-MM) daqui a [n] meses.
String _plusMonths(String today, int n) {
  final t = parseIso(today);
  final d = DateTime.utc(t.year, t.month + n, 1);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}';
}

GoalProgress progressOf(AppState s, Goal g) {
  final d = s.data!;
  return goalProgress(
    current: s.goalCurrent(g),
    target: s.goalTargetBrl(g),
    deadline: g.deadline,
    createdOn: g.createdOn.isEmpty ? d.today : g.createdOn,
    valueAtCreation: s.goalValueAt(g, g.createdOn.isEmpty ? d.today : g.createdOn),
    today: d.today,
    monthlyRate: s.monthlyRate,
  );
}

class GoalCard extends StatelessWidget {
  final AppState s;
  final Goal g;
  const GoalCard(this.s, this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final p = progressOf(s, g);
    final color = switch (p.status) {
      GoalStatus.noRitmo || GoalStatus.concluida => Palette.gain(context),
      GoalStatus.umPoucoAtras => Palette.warn(context),
      GoalStatus.precisaReforcar => Palette.loss(context),
    };
    final gold = Palette.gold(context);
    final owner = g.isCouple ? 'Casal' : cap(d.person(g.personId ?? d.me.id).name);
    final split = g.isCouple && d.people.length > 1;
    final view = s.viewOf(g);
    final ownView = view == g.currency || (g.currency != 'BRL' && s.rate(g.currency) == null);
    String show(double v, String code) => discreet.value && code != 'BRL' ? '$code ••••' : code == 'BRL' ? money(v) : inCurrency(v, code);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: gold.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(15)),
                    alignment: Alignment.center,
                    child: g.country != null
                        ? Text(flagOf(g.country!), style: const TextStyle(fontSize: 26))
                        : Icon(goalIcons[g.icon] ?? Icons.savings_outlined, color: gold),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.name, style: t.titleMedium),
                        Text('$owner · até ${deadlineBr(g.deadline)}', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                      ],
                    ),
                  ),
                  const HelpButton(Topic.meta),
                  if (g.isCouple || g.personId == d.me.id)
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      tooltip: 'Editar meta',
                      onPressed: () => showGoalEditor(context, s, g),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(show(s.brlToView(g, p.current), view), style: numStyle(t.titleLarge)),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                CurrencyViewButton(s, g, compact: true),
                              ]),
                              Text(
                                !ownView
                                    ? 'de ${show(s.brlToView(g, p.target), view)} · meta em ${show(g.target, g.currency)}'
                                    : view != 'BRL'
                                    ? 'de ${show(g.target, view)} · hoje ≈ ${money(p.target)}'
                                    : 'de ${money(g.target)}',
                                style: numStyle(t.bodySmall, weight: FontWeight.w400, color: Palette.muted(context)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Pill(_statusText(p.status), color: color),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(value: p.pct, minHeight: 10, color: color, backgroundColor: Palette.soft(context)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${pct(p.pct)} do caminho',
                      style: numStyle(t.labelMedium, weight: FontWeight.w600, color: Palette.muted(context)),
                    ),
                    if (p.status != GoalStatus.concluida) ...[
                      const SizedBox(height: 12),
                      InfoBox(
                        Icons.lightbulb_outline,
                        p.monthlyNeeded <= 0
                            ? 'Só com o rendimento vocês chegam no prazo.'
                            : split
                            ? 'Para chegar no prazo: ${money(p.monthlyNeeded)} por mês, ou ${money(p.monthlyNeeded / 2)} para cada um.'
                            : 'Para chegar no prazo: ${money(p.monthlyNeeded)} por mês.',
                        color: gold,
                      ),
                    ],
                    if (g.budget != null || g.country != null || d.purchases.any((x) => x.goalId == g.id)) ...[
                      const SizedBox(height: 12),
                      _TripButton(s, g),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GoalsPage extends StatelessWidget {
  final AppState s;
  const GoalsPage(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final visible = d.goals; // as duas pessoas veem todas as metas
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          if (visible.isEmpty)
            SectionCard(
              title: 'Nenhuma meta ainda',
              child: const Text('Crie a primeira meta do casal, por exemplo a reserva de emergência ou uma viagem.'),
            ),
          for (final g in visible) GoalCard(s, g),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: FilledButton.tonalIcon(
              onPressed: () => showGoalEditor(context, s, null),
              icon: const Icon(Icons.add),
              label: const Text('Nova meta'),
            ),
          ),
          SimulatorCard(s),
        ],
      ),
    );
  }
}

/* ------------------------------------------------------------ simulador */

class SimulatorCard extends StatefulWidget {
  final AppState s;
  const SimulatorCard(this.s, {super.key});
  @override
  State<SimulatorCard> createState() => _SimulatorCardState();
}

class _SimulatorCardState extends State<SimulatorCard> {
  final Map<int, double> _monthly = {};
  double _extra = 0;
  final Map<int, double> _base = {};

  /// Média de aportes por mês nos últimos 3 meses (padrão do simulador).
  double _avg(int personId) {
    final d = widget.s.data!;
    final t = parseIso(d.today);
    final from = isoDate(DateTime.utc(t.year, t.month - 2, 1));
    final sum = d.movements
        .where((m) => m.personId == personId && m.type == MoveType.aporte && m.date.compareTo(from) >= 0)
        .fold(0.0, (a, m) => a + m.amount);
    return (sum / 3 / 10).round() * 10.0;
  }

  @override
  void initState() {
    super.initState();
    for (final p in widget.s.data!.people) {
      _base[p.id] = _avg(p.id);
      _monthly[p.id] = _base[p.id]!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, d = s.data!;
    final t = Theme.of(context).textTheme;
    final i = s.monthlyRate;
    final total = _monthly.values.fold(0.0, (a, b) => a + b);
    final baseTotal = _base.values.fold(0.0, (a, b) => a + b);
    final goals = d.goals.where((g) => g.isCouple).toList();
    return SectionCard(
      title: 'Simulador "e se"',
      trailing: const HelpButton(Topic.simulador),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var k = 0; k < d.people.length; k++) ...[
            _SliderLabel(
              leading: PersonAvatar(d.people[k].name, Palette.person(context, k), size: 26),
              label: d.people[k].id == d.me.id ? 'Você, por mês' : '${cap(d.people[k].name)}, por mês',
              value: money(_monthly[d.people[k].id]!, always: true),
            ),
            Slider(
              value: _monthly[d.people[k].id]!.clamp(0, 1000),
              min: 0,
              max: 1000,
              divisions: 100,
              activeColor: Palette.person(context, k),
              label: money(_monthly[d.people[k].id]!, always: true),
              onChanged: (v) => setState(() => _monthly[d.people[k].id] = v),
            ),
          ],
          _SliderLabel(
            leading: Icon(Icons.bolt, color: Palette.gold(context), size: 26),
            label: 'Aporte extra agora',
            value: money(_extra, always: true),
          ),
          Slider(
            value: _extra,
            min: 0,
            max: 5000,
            divisions: 50,
            activeColor: Palette.gold(context),
            label: money(_extra, always: true),
            onChanged: (v) => setState(() => _extra = v),
          ),
          Text('Rendimento usado: ${pct(i)} ao mês (Selic do último mês)', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
          const SizedBox(height: 16),
          if (goals.isEmpty) const Text('Crie uma meta do casal para ver quando ela seria atingida.'),
          for (final g in goals) ...[
            Text(g.name, style: t.titleSmall),
            Builder(
              builder: (_) {
                final cur = s.goalCurrent(g);
                final sim = monthsToReach(cur, s.goalTargetBrl(g), total, i, extra: _extra);
                final base = monthsToReach(cur, s.goalTargetBrl(g), baseTotal, i);
                if (sim == null) return const Text('Com esses valores, a meta não é atingida em 50 anos.');
                final when = deadlineBr(_plusMonths(d.today, sim));
                final diff = base == null ? null : base - sim;
                final cmp = diff == null || diff == 0
                    ? ''
                    : diff > 0
                    ? ', ${diff == 1 ? '1 mês' : '$diff meses'} antes do ritmo atual'
                    : ', ${-diff == 1 ? '1 mês' : '${-diff} meses'} depois do ritmo atual';
                final proj = project(cur, total, i, math.max(sim, 1), extra: _extra).last;
                return Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 12),
                  child: InfoBox(
                    Icons.event_available,
                    sim == 0
                        ? 'Já atingida.'
                        : 'Chega em $when$cmp. Do bolso: ${money(proj.invested, always: true)}; rendimento: ${money(proj.total - proj.invested, always: true)}.',
                    color: Palette.gain(context),
                  ),
                );
              },
            ),
          ],
          if (_monthly[d.me.id] != null && _monthly[d.me.id]! > 0)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () async {
                  final c = (_monthly[d.me.id]! * 100).round();
                  final q = [c, ...d.me.quickCents.where((x) => x != c)].take(3).toList();
                  final err = await s.run((api) => api.updateMe(quickCents: q));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err ?? 'Pronto: ${cents(c)} virou o botão principal do lembrete.')));
                  }
                },
                child: const Text('Usar esse valor'),
              ),
            ),
        ],
      ),
    );
  }
}

class _SliderLabel extends StatelessWidget {
  final Widget leading;
  final String label, value;
  const _SliderLabel({required this.leading, required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          SizedBox(width: 26, child: Center(child: leading)),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: t.bodyMedium)),
          Text(value, style: numStyle(t.titleSmall)),
        ],
      ),
    );
  }
}

/* ------------------------------------------------------------ editor de meta */

Future<void> showGoalEditor(BuildContext context, AppState s, Goal? g) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _GoalEditor(s, g));

class _GoalEditor extends StatefulWidget {
  final AppState s;
  final Goal? g;
  const _GoalEditor(this.s, this.g);
  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  late final _name = TextEditingController(text: widget.g?.name ?? '');
  late final _target = TextEditingController(text: widget.g == null ? '' : (widget.g!.targetCents / 100).toStringAsFixed(0));
  late String _icon = widget.g?.icon ?? 'savings';
  late bool _couple = widget.g?.isCouple ?? true;
  late String _currency = widget.g?.currency ?? 'BRL';
  // orçamento da viagem (opcional)
  late bool _useBudget = widget.g?.budget != null;
  late final TripBudget _b0 = widget.g?.budget ?? const TripBudget();
  late final _nights = TextEditingController(text: '${_b0.nights}');
  late final _people = TextEditingController(text: '${_b0.people}');
  late final _lodging = TextEditingController(text: _num(_b0.lodging));
  late final _food = TextEditingController(text: _num(_b0.food));
  late final _tours = TextEditingController(text: _num(_b0.tours));
  late final _flights = TextEditingController(text: _num(_b0.flightsBrl));
  late final _margin = TextEditingController(text: _num(_b0.margin));

  static String _num(double v) => v == 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll('.', ','));
  static double _val(TextEditingController c) => (parseCents(c.text) ?? 0) / 100;

  TripBudget get _budget => TripBudget(
    nights: _val(_nights).round().clamp(0, 365),
    people: _val(_people).round().clamp(1, 20),
    lodging: _val(_lodging),
    food: _val(_food),
    tours: _val(_tours),
    flightsBrl: _val(_flights),
    margin: _val(_margin),
  );

  /// Reais por 1 unidade da moeda da meta (null: sem cotação ainda).
  double? get _rate => widget.s.rate(_currency);

  /// Recalcula o valor da meta a partir do orçamento (arredonda para cima).
  void _syncTarget() {
    if (!_useBudget) return;
    final total = _budget.total(_rate ?? 0);
    _target.text = total <= 0 ? '' : total.ceil().toString();
  }

  late String _deadline = widget.g?.deadline ?? _plusMonths(widget.s.data!.today, 12);
  late String? _tripDate = widget.g?.tripDate;
  bool get _isTrip => _useBudget || _icon.startsWith('pais:') || _tripDate != null;

  Future<void> _pickTripDate() async {
    final now = parseIso(widget.s.data!.today);
    final picked = await showDatePicker(
      context: context,
      initialDate: _tripDate != null ? parseIso(_tripDate!) : DateTime.utc(int.parse(_deadline.substring(0, 4)), int.parse(_deadline.substring(5, 7)), 1),
      firstDate: now,
      lastDate: DateTime.utc(now.year + 10),
    );
    if (picked == null) return;
    setState(() {
      _tripDate = isoDate(picked);
      _deadline = _tripDate!.substring(0, 7); // o prazo passa a ser o mês da viagem
    });
  }
  bool _busy = false;
  String? _error;

  Future<void> _do(Future<String?> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await f();
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.s.data!.today;
    final months = [for (var n = 1; n <= 120; n++) _plusMonths(today, n)];
    if (!months.contains(_deadline)) months.insert(0, _deadline);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.g == null ? 'Nova meta' : 'Editar meta', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'Nome (ex.: Viagem Chile)'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('moeda-$_currency'),
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'Moeda da meta'),
                items: [
                  for (final c in [brl, ...currencies]) DropdownMenuItem(value: c.code, child: Text('${c.flag}  ${c.name} (${c.code})')),
                ],
                onChanged: (v) => setState(() {
                  _currency = v!;
                  _syncTarget();
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _target,
                readOnly: _useBudget,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _useBudget ? 'Valor da meta (pelo orçamento)' : 'Valor da meta',
                  prefixText: _currency == 'BRL' ? 'R\$ ' : '$_currency ',
                ),
              ),
              SwitchListTile(
                value: _useBudget,
                contentPadding: EdgeInsets.zero,
                title: const Text('Calcular pelo orçamento da viagem'),
                subtitle: const Text('Hospedagem, comida, passeios e passagens'),
                onChanged: (v) => setState(() {
                  _useBudget = v;
                  _syncTarget();
                }),
              ),
              if (_useBudget) _budgetFields(context),
              if (_currency != 'BRL')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'O app guarda a meta em $_currency e converte para reais pela cotação do dia, para mostrar quanto falta.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Palette.muted(context)),
                  ),
                ),
              ?_inflationHint(context),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _deadline,
                decoration: const InputDecoration(labelText: 'Prazo'),
                items: [for (final m in months) DropdownMenuItem(value: m, child: Text(deadlineBr(m)))],
                onChanged: (v) => setState(() => _deadline = v!),
              ),
              if (_isTrip) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTripDate,
                      icon: const Icon(Icons.flight_takeoff),
                      label: Text(_tripDate == null ? 'Data da ida (opcional)' : 'Ida em ${dateBr(_tripDate!)}'),
                    ),
                  ),
                  if (_tripDate != null) IconButton(tooltip: 'Tirar data', onPressed: () => setState(() => _tripDate = null), icon: const Icon(Icons.close)),
                ]),
              ],
              const SizedBox(height: 12),
              Text('País da viagem (aparece a bandeira)', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in [brl, ...currencies])
                    ChoiceChip(
                      label: Text(c.flag, style: const TextStyle(fontSize: 20)),
                      tooltip: c.country,
                      selected: _icon == 'pais:${c.countryCode}',
                      onSelected: (_) => setState(() {
                        _icon = 'pais:${c.countryCode}';
                        _currency = planCurrencyOf(c.code); // sugere a moeda do país (ou dólar, se a moeda dele perde valor rápido)
                        _syncTarget();
                        if (_name.text.trim().isEmpty) _name.text = 'Viagem ${c.country}';
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Ou um ícone', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in goalIcons.entries)
                    ChoiceChip(label: Icon(e.value, size: 20), selected: _icon == e.key, onSelected: (_) => setState(() => _icon = e.key)),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Do casal')),
                  ButtonSegment(value: false, label: Text('Só minha')),
                ],
                selected: {_couple},
                onSelectionChanged: (v) => setState(() => _couple = v.first),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () {
                        final c = parseCents(_target.text);
                        if (_name.text.trim().isEmpty || c == null || c <= 0) {
                          setState(() => _error = 'Preencha o nome e o valor da meta.');
                          return;
                        }
                        _do(
                          () => widget.s.run(
                            (api) => api.saveGoal(
                              id: widget.g?.id,
                              name: _name.text.trim(),
                              icon: _icon,
                              targetCents: c,
                              deadline: _deadline,
                              couple: _couple,
                              currency: _currency,
                              budget: _useBudget ? _budget.toJson() : null,
                              tripDate: _tripDate,
                            ),
                          ),
                        );
                      },
                child: const Text('Salvar'),
              ),
              if (widget.g != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                  onPressed: _busy ? null : () => _do(() => widget.s.run((api) => api.deleteGoal(widget.g!.id))),
                  child: const Text('Apagar meta'),
                ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
    );
  }

  /// País com moeda que perde valor rápido (inflação alta): explica o dólar ou sugere trocar.
  Widget? _inflationHint(BuildContext context) {
    final country = _icon.startsWith('pais:') ? countryOf(_icon.substring(5)) : null;
    if (country == null || !isUnstable(country.code)) return null;
    const plan = 'USD';
    final usingPlan = _currency == plan;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InfoBox(
        Icons.info_outline,
        usingPlan
            ? '${unstableReason(country.code)}: os preços lá sobem rápido. Em dólar, o valor da meta fica estável até a viagem.'
            : '${unstableReason(country.code)}. Planejar em dólar deixa o valor da meta estável.',
        color: Palette.gold(context),
        action: usingPlan
            ? null
            : TextButton(
                onPressed: () => setState(() {
                  _currency = plan;
                  _syncTarget();
                }),
                child: const Text('Usar dólar'),
              ),
      ),
    );
  }

  Widget _budgetFields(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cur = _currency == 'BRL' ? 'R\$ ' : '$_currency ';
    final b = _budget;
    final rate = _rate;
    String v(double x) => inCurrency(x, _currency);
    Widget field(TextEditingController c, String label, {String? prefix, String? suffix, bool integer = false}) => TextField(
      controller: c,
      keyboardType: TextInputType.numberWithOptions(decimal: !integer),
      decoration: InputDecoration(labelText: label, prefixText: prefix, suffixText: suffix),
      onChanged: (_) => setState(_syncTarget),
    );
    Widget line(String label, String detail, double value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: t.bodyMedium),
                Text(detail, style: t.bodySmall?.copyWith(color: Palette.muted(context))),
              ],
            ),
          ),
          Text(v(value), style: numStyle(t.bodyMedium, weight: FontWeight.w600)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: field(_nights, 'Noites', integer: true)),
            const SizedBox(width: 12),
            Expanded(child: field(_people, 'Pessoas', integer: true)),
          ],
        ),
        const SizedBox(height: 12),
        field(_lodging, 'Hospedagem por noite (o quarto)', prefix: cur),
        const SizedBox(height: 12),
        field(_food, 'Comida por pessoa, por dia', prefix: cur),
        const SizedBox(height: 12),
        field(_tours, 'Passeios e transporte por pessoa, por dia', prefix: cur),
        const SizedBox(height: 12),
        field(_flights, 'Passagens e seguro (total)', prefix: 'R\$ '),
        const SizedBox(height: 12),
        field(_margin, 'Folga para imprevistos', suffix: '%'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              line('Hospedagem', '${b.nights} noites × ${v(b.lodging)}', b.lodgingTotal),
              line('Comida', '${b.days} dias × ${b.people} × ${v(b.food)}', b.foodTotal),
              line('Passeios e transporte', '${b.days} dias × ${b.people} × ${v(b.tours)}', b.toursTotal),
              if (b.flightsBrl > 0)
                rate == null
                    ? Text('Sem cotação do $_currency agora: as passagens entram quando a cotação carregar.', style: t.bodySmall)
                    : line(
                        'Passagens e seguro',
                        _currency == 'BRL' ? 'em reais' : '${money(b.flightsBrl, always: true)} pela cotação de hoje',
                        b.flightsIn(rate),
                      ),
              if (b.margin > 0) line('Folga', '${_num(b.margin)}% para imprevistos', b.marginTotal(rate ?? 0)),
              const Divider(height: 16),
              Row(
                children: [
                  Expanded(child: Text('Total da viagem', style: t.titleSmall)),
                  Text(v(b.total(rate ?? 0)), style: numStyle(t.titleMedium)),
                ],
              ),
              if (_currency != 'BRL' && rate != null)
                Text(
                  '≈ ${money(b.total(rate) * rate, always: true)} hoje',
                  textAlign: TextAlign.end,
                  style: t.bodySmall?.copyWith(color: Palette.muted(context)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
