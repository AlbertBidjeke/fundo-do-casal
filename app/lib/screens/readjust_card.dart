// Reajuste do combinado (janeiro e fevereiro): corrige o aporte pela inflação do ano que acabou.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../calc.dart';
import '../format.dart';
import '../readjust.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Para ver o cartão fora de janeiro (teste no navegador): --dart-define=HOJE=2027-01-15. Só este cartão usa.
const _todayOverride = String.fromEnvironment('HOJE');

class ReadjustCard extends StatefulWidget {
  final AppState s;
  const ReadjustCard(this.s, {super.key});
  @override
  State<ReadjustCard> createState() => _ReadjustCardState();
}

class _ReadjustCardState extends State<ReadjustCard> {
  static const _seenKey = 'reajuste_visto'; // ano já respondido (corrigiu ou disse "agora não")
  String? _seen;
  bool _loaded = false; // até ler o celular, o cartão não aparece (não pisca para quem já respondeu)
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) {
        setState(() {
          _seen = p.getString(_seenKey);
          _loaded = true;
        });
      }
    });
  }

  Readjust? _suggestion() {
    final d = widget.s.data!;
    final main = d.me.quickCents.firstOrNull;
    if (main == null) return null;
    return readjustFor(today: _todayOverride.isNotEmpty ? _todayOverride : d.today, ipca: d.ipca, moves: d.movements, personId: d.me.id, cents: main);
  }

  /// Quanto o reajuste adianta a próxima meta do casal, ou quanto soma até o prazo dela.
  String? _effect(Readjust r) {
    final s = widget.s, d = s.data!;
    final month = d.today.substring(0, 7);
    final goals = d.goals.where((g) => g.isCouple && g.deadline != null && g.deadline!.compareTo(month) >= 0 && !g.pausedIn(month)).toList()
      ..sort((a, b) => a.deadline!.compareTo(b.deadline!));
    final g = goals.firstOrNull;
    if (g == null || s.goalCurrent(g) >= s.goalTargetBrl(g)) return null;
    // cada um no valor principal de hoje; muda só o meu
    final monthly = {for (final p in d.people) p.id: (p.quickCents.firstOrNull ?? 0) / 100};
    final before = s.forecastGoals(monthly)[g.id];
    final after = s.forecastGoals({...monthly, d.me.id: r.toCents / 100})[g.id];
    if (before != null && after != null && before - after >= 1) {
      final n = before - after;
      return 'Com isso, ${g.name} chega ${n == 1 ? '1 mês' : '$n meses'} antes.';
    }
    final left = math.max(0, monthsUntil(d.today, g.deadline!));
    if (left <= 0 || discreet.value) return null;
    return 'Até ${deadlineBr(g.deadline!)}, são ${money((r.toCents - r.fromCents) / 100 * left)} a mais para ${g.name}.';
  }

  Future<void> _remember(Readjust r) async {
    setState(() => _seen = '${r.year}');
    await (await SharedPreferences.getInstance()).setString(_seenKey, '${r.year}');
  }

  Future<void> _apply(Readjust r) async {
    final s = widget.s, d = s.data!;
    final messenger = ScaffoldMessenger.of(context);
    final prog = d.programadoOf(d.me.id);
    final quick = [r.toCents, ...d.me.quickCents.skip(1).where((c) => c != r.toCents)].take(3).toList();
    setState(() => _busy = true);
    final err = await s.run((api) async {
      await api.updateMe(quickCents: quick);
      // a compra programada no mesmo valor acompanha (no app; no banco, a pessoa muda lá)
      if (prog != null && prog.cents == r.fromCents) await api.saveProgramado(r.toCents, prog.day);
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == null) await _remember(r);
    messenger.showSnackBar(SnackBar(
      content: Text(err ??
          'Pronto: seu aporte agora é de ${cents(r.toCents)}.'
              '${prog != null && prog.cents == r.fromCents ? ' Lembre de mudar também a compra programada no app do banco.' : ''}'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final r = _suggestion();
    if (r == null || !_loaded || _seen == '${r.year}') return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final infl = pct(r.inflation);
    final months = r.partialYear ? ' (de ${monthName('${r.from}-01')} a dezembro, desde que você começou com esse valor)' : '';
    final effect = _effect(r);
    return SectionCard(
      title: 'Reajuste do combinado',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          discreet.value
              ? 'A inflação de ${r.year}$months foi de $infl. Para o seu aporte continuar valendo o mesmo, ele precisa subir $infl.'
              : 'A inflação de ${r.year}$months foi de $infl. Para o seu aporte de ${cents(r.fromCents)} continuar valendo o mesmo, '
                  'ele passaria para ${cents(r.toCents)}.',
          style: t.bodyMedium?.copyWith(height: 1.35),
        ),
        if (effect != null) ...[
          const SizedBox(height: 10),
          InfoBox(Icons.flight_takeoff, effect, color: Palette.gold(context)),
        ],
        // metas marcadas para acompanhar a inflação: a correção de janeiro é automática
        if (widget.s.data!.goals.any((g) => g.inflationAdjusted && g.currency == 'BRL' && widget.s.goalInflation(g) > 1)) ...[
          const SizedBox(height: 10),
          Text('As metas em reais marcadas para acompanhar a inflação já subiram sozinhas.', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton(
              onPressed: _busy ? null : () => _apply(r),
              child: Text(discreet.value ? 'Corrigir o aporte' : 'Corrigir para ${cents(r.toCents)}'),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: _busy ? null : () => _remember(r), child: const Text('Agora não')),
        ]),
      ]),
    );
  }
}
