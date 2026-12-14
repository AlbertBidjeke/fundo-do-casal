// Divisão do fundo entre as metas: cada meta conta só com a parte dela (por ordem ou por porcentagem).

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../fund_split.dart';
import '../help.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

// Cores das metas na barra: ordem fixa, validada para daltonismo nos dois temas (8 no máximo; da 9ª em diante, cinza).
const _light = [Color(0xFF257DE0), Color(0xFFF47230), Color(0xFF00B894), Color(0xFFF2A600), Color(0xFFEE7FAC), Color(0xFF008A17), Color(0xFF6A4CE2), Color(0xFFEC4647)];
const _dark = [Color(0xFF338CED), Color(0xFFE76624), Color(0xFF00A888), Color(0xFFD28E05), Color(0xFFE24D8B), Color(0xFF0AAC23), Color(0xFF9887EF), Color(0xFFEB6263)];

/// A cor segue a meta (pela ordem em que as metas foram criadas), não a posição dela na divisão.
Color goalColor(BuildContext context, AppData d, int goalId) {
  // as secretas da outra pessoa contam, para a cor de cada meta ser a mesma nos dois celulares
  final ids = [...d.goals.map((g) => g.id), for (final (id, _) in d.secretGoals) id]..sort();
  final i = ids.indexOf(goalId);
  if (i < 0 || i >= _light.length) return Palette.muted(context);
  return (isDark(context) ? _dark : _light)[i];
}

/// "1ª na ordem do fundo" ou "60% do fundo" (só com mais de uma meta).
String? splitLabel(AppState s, Goal g) {
  final d = s.data!;
  if (d.goals.length < 2) return null;
  final cfg = s.splitConfig;
  if (g.secret) return 'fica com a sobra';
  if (cfg.mode == SplitMode.porcentagem) return '${(cfg.pct[g.id] ?? 0).round()}% do fundo';
  // a posição conta só as metas do combinado (as secretas ficam com a sobra, depois de todas)
  final i = orderedGoals([...s.splitGoals(d.today).where((x) => !x.secret)], cfg.order).indexWhere((x) => x.id == g.id);
  return i < 0 ? null : '${i + 1}ª na ordem do fundo';
}

/// As metas na ordem em que aparecem na divisão: a ordem do fundo, ou da maior porcentagem para a menor.
List<Goal> _inSplitOrder(AppState s, SplitConfig cfg) {
  final d = s.data!;
  final byId = {for (final g in d.goals) g.id: g};
  // as secretas ficam com a sobra, depois de todas
  final secret = [for (final g in d.goals) if (g.secret) g]..sort((a, b) => (a.deadline ?? '9999-12').compareTo(b.deadline ?? '9999-12'));
  if (cfg.mode == SplitMode.ordem) {
    return [for (final x in orderedGoals(s.splitGoals(d.today), cfg.order)) if (byId[x.id]?.secret == false) byId[x.id]!, ...secret];
  }
  return [...d.goals.where((g) => !g.secret)]..sort((a, b) => (cfg.pct[b.id] ?? 0).compareTo(cfg.pct[a.id] ?? 0))..addAll(secret);
}

/// Cartão "Divisão do fundo" na aba Metas: barra com a parte de cada meta e o que está livre.
class FundSplitCard extends StatelessWidget {
  final AppState s;
  const FundSplitCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final cfg = s.splitConfig;
    final split = s.splitAt();
    final goals = _inSplitOrder(s, cfg);
    final needs = {for (final x in s.splitGoals(d.today)) x.id: x.need};
    final total = split.byGoal.values.fold(0.0, (a, b) => a + b) + split.free;
    final parts = [
      for (final g in goals) (goalColor(context, d, g.id), split.of(g.id)),
      (Palette.muted(context).withValues(alpha: 0.35), split.free),
    ];
    String share(double v) => total <= 0 ? '0%' : pct(v / total);
    return SectionCard(
      title: 'Divisão do fundo',
      trailing: const HelpButton(Topic.divisao),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          cfg.mode == SplitMode.ordem
              ? 'Por ordem: o dinheiro enche uma meta de cada vez, na ordem abaixo. Assim nenhum real conta duas vezes.'
              : 'Por porcentagem: cada meta fica com uma parte do fundo. Assim nenhum real conta duas vezes.',
          style: t.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: 14),
        Semantics(
          label: 'Divisão do fundo: ${[for (final g in goals) '${g.name} ${share(split.of(g.id))}', 'livre ${share(split.free)}'].join(', ')}',
          child: SplitBar(parts),
        ),
        const SizedBox(height: 10),
        for (var k = 0; k < goals.length; k++)
          _LegendRow(
            color: goalColor(context, d, goals[k].id),
            title: cfg.mode == SplitMode.ordem ? '${k + 1}. ${goals[k].name}' : goals[k].name,
            subtitle: [
              if (!goals[k].isCouple) cap(d.person(goals[k].personId!).name),
              '${share(split.of(goals[k].id))} do fundo',
              if ((needs[goals[k].id] ?? 0) <= 0)
                'já tem tudo comprado'
              else if (split.of(goals[k].id) >= needs[goals[k].id]! - 0.01)
                'tem tudo o que precisa',
            ].join(' · '),
            value: money(split.of(goals[k].id)),
          ),
        if (split.free > 0.005)
          _LegendRow(
            color: Palette.muted(context).withValues(alpha: 0.35),
            title: 'Livre, sem meta',
            subtitle: '${share(split.free)} do fundo',
            value: money(split.free),
          ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(onPressed: () => showSplitEditor(context, s), icon: const Icon(Icons.tune, size: 18), label: const Text('Mudar a divisão')),
        ),
      ]),
    );
  }
}

/// Barra fina com um pedaço por meta (e o livre no fim), com 2 px de folga entre os pedaços.
class SplitBar extends StatelessWidget {
  final List<(Color, double)> parts;
  const SplitBar(this.parts, {super.key});

  @override
  Widget build(BuildContext context) {
    final shown = parts.where((p) => p.$2 > 0.005).toList();
    final total = shown.fold(0.0, (a, p) => a + p.$2);
    if (total <= 0) {
      return Container(height: 14, decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(4)));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 14,
        // stretch: sem isso o pedaço (ColoredBox sem filho) fica com altura zero e a barra some
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var k = 0; k < shown.length; k++) ...[
            if (k > 0) const SizedBox(width: 2),
            Expanded(flex: (shown[k].$2 / total * 1000).round().clamp(1, 1000), child: ColoredBox(color: shown[k].$1)),
          ],
        ]),
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  final Color color;
  final String title, subtitle, value;
  const _LegendRow({required this.color, required this.title, required this.subtitle, required this.value});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
            Text(subtitle, style: t.bodySmall?.copyWith(color: Palette.muted(context))),
          ]),
        ),
        const SizedBox(width: 8),
        Text(value, style: numStyle(t.bodyLarge)),
      ]),
    );
  }
}

/* ------------------------------------------------------------ editor */

Future<void> showSplitEditor(BuildContext context, AppState s) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _SplitEditor(s));

class _SplitEditor extends StatefulWidget {
  final AppState s;
  const _SplitEditor(this.s);
  @override
  State<_SplitEditor> createState() => _SplitEditorState();
}

class _SplitEditorState extends State<_SplitEditor> {
  late SplitMode _mode = widget.s.splitConfig.mode;
  // a meta secreta não entra no combinado: fica com a sobra (e a outra pessoa nem a vê)
  late final List<int> _order = [for (final g in _inSplitOrder(widget.s, widget.s.splitConfig.copyWithMode(SplitMode.ordem))) if (!g.secret) g.id];
  late final Map<int, double> _pct = _initialPct();
  bool _saving = false;

  Map<int, double> _initialPct() {
    final cfg = widget.s.splitConfig, goals = widget.s.data!.goals.where((g) => !g.secret).toList();
    if (cfg.pct.isNotEmpty) return {for (final g in goals) g.id: cfg.pct[g.id] ?? 0};
    // primeira vez: parte igual para cada meta, em passos de 5%
    final each = goals.isEmpty ? 0.0 : (100 / goals.length / 5).floor() * 5.0;
    return {for (final g in goals) g.id: each};
  }

  SplitConfig get _cfg => SplitConfig(mode: _mode, order: _order, pct: _pct);
  double get _sum => _pct.values.fold(0.0, (a, b) => a + b);

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context), nav = Navigator.of(context);
    setState(() => _saving = true);
    final err = await widget.s.run((api) => api.saveSplit(_cfg.toJson()));
    if (!mounted) return;
    setState(() => _saving = false);
    if (err == null) nav.pop();
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Divisão salva. Cada meta já mostra a parte dela.')));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, d = s.data!;
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final preview = splitFund(s.splitGoals(d.today), s.fundPools(d.today), _cfg);
    final byId = {for (final g in d.goals) g.id: g};
    final over = _mode == SplitMode.porcentagem && _sum > 100.001;
    String gets(int id) => 'fica com ${money(preview.of(id))}';
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Divisão do fundo', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text('Só muda a conta de cada meta: o dinheiro continua onde está.', style: t.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: 16),
          SegmentedButton<SplitMode>(
            segments: const [
              ButtonSegment(value: SplitMode.ordem, label: Text('Por ordem'), icon: Icon(Icons.format_list_numbered)),
              ButtonSegment(value: SplitMode.porcentagem, label: Text('Por porcentagem'), icon: Icon(Icons.pie_chart_outline)),
            ],
            selected: {_mode},
            onSelectionChanged: (x) => setState(() => _mode = x.first),
          ),
          const SizedBox(height: 12),
          Text(
            _mode == SplitMode.ordem
                ? 'O dinheiro enche a primeira meta; quando ela tem tudo o que precisa, o resto vai para a próxima. Use as setas para mudar a ordem.'
                : 'Cada meta fica com uma parte do fundo. Se uma meta já tem o que precisa, a sobra dela vai para as outras.',
            style: t.bodySmall?.copyWith(color: muted, height: 1.35),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // listas entre colchetes: sem eles o "else" abaixo se prende ao "if (... case final g?)" de dentro do for
                if (_mode == SplitMode.ordem) ...[
                  for (var k = 0; k < _order.length; k++)
                    if (byId[_order[k]] case final g?)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: goalColor(context, d, g.id),
                            child: Text('${k + 1}', style: t.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(g.name, style: t.titleSmall),
                              Text(
                                [if (!g.isCouple) cap(d.person(g.personId!).name), gets(g.id)].join(' · '),
                                style: t.bodySmall?.copyWith(color: muted),
                              ),
                            ]),
                          ),
                          IconButton(
                            tooltip: 'Subir ${g.name}',
                            onPressed: k == 0 ? null : () => setState(() => _order.insert(k - 1, _order.removeAt(k))),
                            icon: const Icon(Icons.arrow_upward),
                          ),
                          IconButton(
                            tooltip: 'Descer ${g.name}',
                            onPressed: k == _order.length - 1 ? null : () => setState(() => _order.insert(k + 1, _order.removeAt(k))),
                            icon: const Icon(Icons.arrow_downward),
                          ),
                        ]),
                      ),
                ] else ...[
                  for (final g in d.goals.where((g) => !g.secret))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Container(width: 12, height: 12, decoration: BoxDecoration(color: goalColor(context, d, g.id), borderRadius: BorderRadius.circular(3))),
                          const SizedBox(width: 10),
                          Expanded(child: Text(g.isCouple ? g.name : '${g.name} · ${cap(d.person(g.personId!).name)}', style: t.titleSmall)),
                          Text('${_pct[g.id]!.round()}%', style: numStyle(t.titleSmall)),
                        ]),
                        Slider(
                          value: _pct[g.id]!.clamp(0, 100),
                          min: 0,
                          max: 100,
                          divisions: 20,
                          activeColor: goalColor(context, d, g.id),
                          label: '${_pct[g.id]!.round()}%',
                          onChanged: (v) => setState(() => _pct[g.id] = v),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 22),
                          child: Text(gets(g.id), style: t.bodySmall?.copyWith(color: muted)),
                        ),
                      ]),
                    ),
                ],
              ]),
            ),
          ),
          if (_mode == SplitMode.porcentagem) ...[
            const SizedBox(height: 10),
            Text(
              over
                  ? 'Passou de 100%: diminua alguma meta.'
                  : _sum < 99.999
                  ? 'Somando ${_sum.round()}%. Os outros ${(100 - _sum).round()}% ficam livres, sem meta.'
                  : 'Somando 100%.',
              style: t.bodyMedium?.copyWith(color: over ? Palette.loss(context) : muted, fontWeight: over ? FontWeight.w600 : null),
            ),
          ],
          if (preview.free > 0.005) ...[
            const SizedBox(height: 6),
            Text('Livre, sem meta: ${money(preview.free)}', style: t.bodySmall?.copyWith(color: muted)),
          ],
          const SizedBox(height: 16),
          FilledButton(onPressed: _saving || over ? null : _save, child: Text(_saving ? 'Salvando...' : 'Salvar')),
        ]),
      ),
    );
  }
}
