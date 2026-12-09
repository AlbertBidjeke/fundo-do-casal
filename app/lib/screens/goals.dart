import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../help.dart';
import '../model.dart';
import '../state.dart';
import '../widgets.dart';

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
    target: g.target,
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
    final cs = Theme.of(context).colorScheme;
    final p = progressOf(s, g);
    final color = switch (p.status) {
      GoalStatus.noRitmo || GoalStatus.concluida => cs.primary,
      GoalStatus.umPoucoAtras => Colors.amber.shade800,
      GoalStatus.precisaReforcar => cs.error,
    };
    final owner = g.isCouple ? 'Casal' : d.person(g.personId ?? d.me.id).name;
    final split = g.isCouple && d.people.length > 1;
    return SectionCard(
      title: g.name,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        const HelpButton(Topic.meta),
        if (g.isCouple || g.personId == d.me.id)
          IconButton(icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => showGoalEditor(context, s, g)),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(goalIcons[g.icon] ?? Icons.savings_outlined, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(child: Text('$owner · até ${deadlineBr(g.deadline)}')),
          Text(_statusText(p.status), style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 12),
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: p.pct, minHeight: 12, color: color)),
        const SizedBox(height: 8),
        Text('${pct(p.pct)} · ${money(p.current)} de ${money(g.target)}'),
        if (p.status != GoalStatus.concluida) ...[
          const SizedBox(height: 4),
          Text(
            p.monthlyNeeded <= 0
                ? 'Só com o rendimento vocês chegam no prazo.'
                : split
                    ? 'Para chegar no prazo: ${money(p.monthlyNeeded)} por mês (${money(p.monthlyNeeded / 2)} para cada um).'
                    : 'Para chegar no prazo: ${money(p.monthlyNeeded)} por mês.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ]),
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
      child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        if (visible.isEmpty)
          SectionCard(
            title: 'Nenhuma meta ainda',
            child: const Text('Crie a primeira meta do casal, por exemplo a reserva de emergência ou uma viagem.'),
          ),
        for (final g in visible) GoalCard(s, g),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: OutlinedButton.icon(onPressed: () => showGoalEditor(context, s, null), icon: const Icon(Icons.add), label: const Text('Nova meta')),
        ),
        SimulatorCard(s),
      ]),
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
    final sum = d.movements.where((m) => m.personId == personId && m.type == MoveType.aporte && m.date.compareTo(from) >= 0).fold(0.0, (a, m) => a + m.amount);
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final p in d.people) ...[
          Text('${p.id == d.me.id ? 'Você' : p.name}: ${money(_monthly[p.id]!, always: true)} por mês'),
          Slider(
            value: _monthly[p.id]!.clamp(0, 1000),
            min: 0,
            max: 1000,
            divisions: 100,
            label: money(_monthly[p.id]!, always: true),
            onChanged: (v) => setState(() => _monthly[p.id] = v),
          ),
        ],
        Text('Aporte extra agora: ${money(_extra, always: true)}'),
        Slider(value: _extra, min: 0, max: 5000, divisions: 50, label: money(_extra, always: true), onChanged: (v) => setState(() => _extra = v)),
        Text('Rendimento usado: ${pct(i)} ao mês (Selic do último mês)', style: t.bodySmall),
        const Divider(height: 24),
        if (goals.isEmpty) const Text('Crie uma meta do casal para ver quando ela seria atingida.'),
        for (final g in goals) ...[
          Text(g.name, style: t.titleSmall),
          Builder(builder: (_) {
            final cur = s.goalCurrent(g);
            final sim = monthsToReach(cur, g.target, total, i, extra: _extra);
            final base = monthsToReach(cur, g.target, baseTotal, i);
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
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: Text(
                sim == 0
                    ? 'Já atingida.'
                    : 'Chega em $when$cmp. Do bolso: ${money(proj.invested, always: true)}; rendimento: ${money(proj.total - proj.invested, always: true)}.',
              ),
            );
          }),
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
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Pronto: ${cents(c)} virou o botão principal do lembrete.')));
                }
              },
              child: const Text('Usar esse valor'),
            ),
          ),
      ]),
    );
  }
}

/* ------------------------------------------------------------ editor de meta */

Future<void> showGoalEditor(BuildContext context, AppState s, Goal? g) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _GoalEditor(s, g),
    );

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
  late String _deadline = widget.g?.deadline ?? _plusMonths(widget.s.data!.today, 12);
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
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.g == null ? 'Nova meta' : 'Editar meta', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'Nome (ex.: Viagem Chile)', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(
              controller: _target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Valor da meta', prefixText: 'R\$ ', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _deadline,
              decoration: const InputDecoration(labelText: 'Prazo', border: OutlineInputBorder()),
              items: [for (final m in months) DropdownMenuItem(value: m, child: Text(deadlineBr(m)))],
              onChanged: (v) => setState(() => _deadline = v!),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final e in goalIcons.entries)
                ChoiceChip(label: Icon(e.value, size: 20), selected: _icon == e.key, onSelected: (_) => setState(() => _icon = e.key)),
            ]),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: true, label: Text('Do casal')), ButtonSegment(value: false, label: Text('Só minha'))],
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
                      _do(() => widget.s.run((api) => api.saveGoal(id: widget.g?.id, name: _name.text.trim(), icon: _icon, targetCents: c, deadline: _deadline, couple: _couple)));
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
          ]),
        ),
      ),
    );
  }
}
