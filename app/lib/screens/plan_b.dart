import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../budget.dart';
import '../calc.dart';
import '../currency.dart';
import '../format.dart';
import '../fund_split.dart' show addMonths;
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import 'rate_choice.dart';

/// Contas do Plano B de uma meta atrasada, no ritmo dos últimos 3 meses e com a divisão do fundo de vocês.
class PlanB {
  /// Quanto ela teria no prazo, no ritmo de agora (reais).
  final double projected;
  final double target;
  final int monthsLeft;

  /// Quanto a mais por mês, no total, faz ela chegar no prazo (0: já chega; null: nem com muito mais).
  final double? extra;

  /// Em quantos meses ela chega no ritmo de agora (null: mais de 50 anos).
  final int? arrives;
  const PlanB(this.projected, this.target, this.monthsLeft, this.extra, this.arrives);

  double get shortfall => math.max(0.0, target - projected);
}

/// Quanto cortar do orçamento da viagem para faltar [shortfall] a menos (na moeda da meta): quantas noites a menos
/// (0: só com noites não dá) e até quanto a hospedagem por noite (null: só com hospedagem não dá). A folga acompanha.
({int nights, double? lodging}) budgetCuts(TripBudget b, double shortfall) {
  final keep = 1 + b.margin / 100;
  final perNight = (b.lodging + (b.food + b.tours) * b.people) * keep;
  final fewer = perNight <= 0 ? 0 : (shortfall / perNight).ceil();
  final lodging = b.nights <= 0 || b.lodging <= 0 ? null : b.lodging - shortfall / (b.nights * keep);
  return (
    nights: fewer > 0 && fewer < b.nights ? fewer : 0,
    lodging: lodging != null && lodging > 0 ? (lodging * 100).floorToDouble() / 100 : null,
  );
}

PlanB planBFor(AppState s, Goal g) {
  final d = s.data!;
  final left = math.max(0, monthsUntil(d.today, g.deadline!));
  final base = s.recentMonthly;
  final target = s.goalTargetBrl(g);
  final projected = s.splitInMonths(left, base).of(g.id) + s.purchasedBrl(g) + s.investedFor(g);
  // o aporte a mais entra para quem paga a meta: os dois (meio a meio) ou a dona dela
  final owners = g.personId == null ? [for (final p in d.people) p.id] : [g.personId!];
  bool reaches(double more) {
    final monthly = {...base};
    for (final p in owners) {
      monthly[p] = (monthly[p] ?? 0) + more / owners.length;
    }
    final n = s.forecastGoals(monthly, maxMonths: left)[g.id];
    return n != null && n <= left;
  }

  double? extra;
  if (reaches(0)) {
    extra = 0;
  } else if (left > 0) {
    var hi = math.max(100.0, target);
    while (!reaches(hi) && hi < 1e9) {
      hi *= 2;
    }
    if (hi < 1e9) {
      var lo = 0.0;
      for (var k = 0; k < 25; k++) {
        final mid = (lo + hi) / 2;
        if (reaches(mid)) {
          hi = mid;
        } else {
          lo = mid;
        }
      }
      extra = hi;
    }
  }
  return PlanB(projected, target, left, extra, s.paceForecast[g.id]);
}

Future<void> showPlanB(BuildContext context, AppState s, Goal g) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _PlanBSheet(s, g));

class _PlanBSheet extends StatefulWidget {
  final AppState s;
  final Goal g;
  const _PlanBSheet(this.s, this.g);
  @override
  State<_PlanBSheet> createState() => _PlanBSheetState();
}

class _PlanBSheetState extends State<_PlanBSheet> {
  bool _busy = false;

  // trocar a Selic da conta (hoje ou Focus) refaz o plano na hora
  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    widget.s.addListener(_changed);
  }

  @override
  void dispose() {
    widget.s.removeListener(_changed);
    super.dispose();
  }
  String? _error;

  /// Salva a meta trocando só o prazo, o valor ou o orçamento.
  Future<void> _save({String? deadline, int? targetCents, TripBudget? budget, required String done}) async {
    final s = widget.s, g = widget.g, d = s.data!;
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await s.run((api) => api.saveGoal(
          id: g.id,
          name: g.name,
          icon: g.icon,
          targetCents: targetCents ?? g.targetCents,
          deadline: deadline ?? g.deadline,
          couple: g.isCouple,
          currency: g.currency,
          budget: (budget ?? g.budget)?.toJson(),
          tripDate: g.tripDate,
          inflationAdjusted: g.inflationAdjusted,
          // valor novo vale em preços de hoje; sem mexer no valor, a correção continua de onde estava
          inflationSince: !g.inflationAdjusted ? null : targetCents != null ? d.today.substring(0, 7) : s.goalInflationBase(g),
        ));
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, g = widget.g, d = s.data!, b = planBFor(s, g);
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final dl = g.deadline!;
    final month = d.today.substring(0, 7);
    final split = g.isCouple && d.people.length > 1;
    final canEdit = g.isCouple || g.personId == d.me.id;
    final arrival = b.arrives == null ? null : addMonths(month, b.arrives!);
    final fine = b.shortfall < 1;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Plano B para ${g.name}', style: t.headlineSmall),
              const SizedBox(height: 8),
              RateChoice(s),
              Text(
                fine
                    ? 'No ritmo dos últimos 3 meses, ela chega até ${deadlineBr(dl)} mesmo assim. O selo compara com uma linha reta '
                        'do começo ao prazo; mantendo o ritmo, dá certo.'
                    : discreet.value
                    ? 'No ritmo dos últimos 3 meses, ela não chega até ${deadlineBr(dl)}. Três saídas, que dá para combinar:'
                    : 'No ritmo dos últimos 3 meses, em ${deadlineBr(dl)} ela teria ${money(b.projected)} de ${money(b.target)}. '
                        'Três saídas, que dá para combinar:',
                style: t.bodyMedium?.copyWith(color: muted),
              ),
              if (!fine) ...[
                const SizedBox(height: 12),
                _Option(
                  Icons.savings_outlined,
                  'Aportar mais',
                  b.monthsLeft == 0
                      ? 'O prazo é este mês: um aporte extra de ${money(b.shortfall)} completa a meta.'
                      : b.extra == null
                      ? 'Nem com muito mais por mês ela chega a tempo: vale adiar ou baratear.'
                      : 'Mais ${money(b.extra!)} por mês até ${deadlineBr(dl)}${split ? ', ou ${money(b.extra! / 2)} de cada um' : ''}. '
                          'O simulador "e se" mostra outras combinações.',
                ),
                _Option(
                  Icons.event_repeat,
                  'Adiar o prazo',
                  arrival == null
                      ? 'No ritmo de agora ela demora mais de 50 anos: adiar sozinho não resolve.'
                      : g.tripDate != null
                      ? 'No ritmo de agora, o dinheiro fica pronto em ${deadlineBr(arrival)}. A data da ida muda em Editar.'
                      : 'No ritmo de agora, ela chega em ${deadlineBr(arrival)}.',
                  action: canEdit && arrival != null && g.tripDate == null && arrival.compareTo(dl) > 0
                      ? FilledButton.tonal(
                          onPressed: _busy ? null : () => _save(deadline: arrival, done: 'Prazo de ${g.name}: ${deadlineBr(arrival)}.'),
                          child: Text('Mudar o prazo para ${deadlineBr(arrival)}'),
                        )
                      : null,
                ),
                ..._cheaper(context, canEdit),
              ],
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
    );
  }

  /// Baratear: menos noites ou hospedagem mais barata (viagem com orçamento), ou uma meta menor.
  List<Widget> _cheaper(BuildContext context, bool canEdit) {
    final s = widget.s, g = widget.g, b = planBFor(s, g);
    final rate = s.rate(g.currency) ?? 0;
    String v(double x) => discreet.value && g.currency != 'BRL' ? '${g.currency} ••••' : g.currency == 'BRL' ? money(x) : inCurrency(x, g.currency);
    final budget = g.budget;
    if (budget != null && rate > 0) {
      final cuts = budgetCuts(budget, b.shortfall / rate); // na moeda da meta
      final fewer = cuts.nights, lodging = cuts.lodging;
      final options = <Widget>[];
      if (fewer > 0) {
        final nb = budget.copyWith(nights: budget.nights - fewer);
        final total = nb.total(rate).ceil();
        options.add(_Option(
          Icons.nights_stay_outlined,
          'Menos noites',
          'Com ${fewer == 1 ? '1 noite' : '$fewer noites'} a menos (${nb.nights} em vez de ${budget.nights}), a viagem cabe no ritmo de agora.',
          action: canEdit
              ? FilledButton.tonal(
                  onPressed: _busy ? null : () => _save(targetCents: total * 100, budget: nb, done: 'Orçamento com ${nb.nights} noites.'),
                  child: Text('Usar ${nb.nights} noites'),
                )
              : null,
        ));
      }
      if (lodging != null) {
        final nb = budget.copyWith(lodging: lodging);
        final total = nb.total(rate).ceil();
        options.add(_Option(
          Icons.hotel_outlined,
          'Hospedagem mais barata',
          'Com hospedagem de até ${v(nb.lodging)} por noite (hoje: ${v(budget.lodging)}), cabe no ritmo de agora.',
          action: canEdit
              ? FilledButton.tonal(
                  onPressed: _busy ? null : () => _save(targetCents: total * 100, budget: nb, done: 'Orçamento com hospedagem de ${v(nb.lodging)}.'),
                  child: const Text('Usar esse valor'),
                )
              : null,
        ));
      }
      if (options.isEmpty) {
        options.add(const _Option(Icons.content_cut, 'Baratear', 'Só cortando noites ou hospedagem não fecha: combine com as outras saídas.'));
      }
      return options;
    }
    // meta digitada: uma versão mais barata, que cabe no ritmo de agora
    if (rate <= 0 || b.projected <= 0) return const [];
    final value = (b.projected / rate).floorToDouble();
    return [
      _Option(
        Icons.content_cut,
        'Baratear',
        'Uma versão mais barata: com a meta em ${v(value)}, ela chega até ${deadlineBr(g.deadline!)} no ritmo de agora.',
        action: canEdit && value >= 1
            ? FilledButton.tonal(
                onPressed: _busy ? null : () => _save(targetCents: (value * 100).round(), done: 'Meta de ${g.name}: ${v(value)}.'),
                child: Text('Mudar a meta para ${v(value)}'),
              )
            : null,
      ),
    ];
  }
}

class _Option extends StatelessWidget {
  final IconData icon;
  final String title, text;
  final Widget? action;
  const _Option(this.icon, this.title, this.text, {this.action});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 22, color: Palette.gold(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: t.titleSmall),
              const SizedBox(height: 2),
              Text(text, style: t.bodyMedium),
              if (action != null) ...[const SizedBox(height: 8), action!],
            ]),
          ),
        ]),
      ),
    );
  }
}
