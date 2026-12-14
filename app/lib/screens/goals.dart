import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../budget.dart';
import '../couple_dates.dart' show revealDay;
import '../calc.dart';
import '../currency.dart';
import '../deadline.dart';
import '../format.dart';
import '../help.dart';
import '../inflation.dart' show firstGoalCorrection;
import '../model.dart';
import '../photos.dart';
import '../state.dart';
import '../theme.dart';
import '../trip.dart';
import '../widgets.dart';
import 'fund_split_card.dart';
import 'goal_pause.dart';
import 'goal_timeline.dart';
import 'copom_card.dart';
import 'couple_goals_cards.dart';
import 'plan_b.dart';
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
  'redeem': Icons.redeem,
};

/// Revela a meta secreta: a outra pessoa passa a ver nome, valor e prazo.
Future<void> revealGoal(BuildContext context, AppState s, Goal g) async {
  final partner = s.data!.partner;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Revelar a surpresa?'),
      content: Text('${partner == null ? 'A outra pessoa' : cap(partner.name)} passa a ver "${g.name}", o valor e o prazo.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Ainda não')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Revelar 🎁')),
      ],
    ),
  );
  if (ok != true) return;
  final err = await s.run((api) => api.saveGoal(
        id: g.id,
        name: g.name,
        icon: g.icon,
        targetCents: g.targetCents,
        deadline: g.deadline,
        couple: false,
        currency: g.currency,
        budget: g.budget?.toJson(),
        tripDate: g.tripDate,
        secret: false,
      ));
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Surpresa revelada! 🎉')));
}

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
    final todo = s.data!.checklist.where((c) => c.goalId == g.id && !c.done).length;
    final cancel = trip.deadlines.length;
    final details = [
      n == 0 ? 'nenhuma compra ainda' : n == 1 ? '1 compra' : '$n compras',
      if (todo > 0) todo == 1 ? '1 tarefa a fazer' : '$todo tarefas a fazer',
      if (cancel > 0) cancel == 1 ? '1 prazo de cancelamento' : '$cancel prazos de cancelamento',
    ];
    final t = Theme.of(context).textTheme;
    return FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        alignment: Alignment.centerLeft,
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      ),
      onPressed: () => openTrip(context, s, g),
      icon: const Icon(Icons.luggage_outlined, size: 22),
      label: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('Viagem'),
            Text(details.join(' · '), overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: Palette.muted(context))),
          ]),
        ),
        const Icon(Icons.chevron_right, size: 20),
      ]),
    );
  }
}

/// Selo do prazo: "jul/2027 · faltam 7 meses". Verde, dourado nos últimos 3 meses, vermelho se passou.
class DeadlineSeal extends StatelessWidget {
  final String today;
  final Goal g;
  final bool done;
  const DeadlineSeal(this.today, this.g, {this.done = false, super.key});

  @override
  Widget build(BuildContext context) {
    // meta sem prazo (e sem data de ida): só o selo "Sem prazo"
    final info = g.deadline == null && g.tripDate == null ? null : deadlineInfo(today, g.deadline ?? noDeadline, tripDate: g.tripDate);
    final color = done || info == null
        ? Palette.gain(context)
        : switch (info.tone) {
            DeadlineTone.ok => Palette.gain(context),
            DeadlineTone.soon => Palette.gold(context),
            DeadlineTone.passed => Palette.loss(context),
          };
    final when = info?.when ?? 'Sem prazo';
    final text = done ? '$when · concluída' : info == null ? when : '$when · ${info.left}';
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
          done ? Icons.event_available : g.tripDate != null ? Icons.flight_takeoff : info == null ? Icons.all_inclusive : Icons.calendar_month_outlined,
          size: 15,
          color: color,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: numStyle(Theme.of(context).textTheme.labelMedium, weight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ]),
    );
  }
}

/// Barra de progresso da meta com a marca de onde deveriam estar hoje pelo plano.
class GoalBar extends StatelessWidget {
  final double value;
  final double? today;
  final Color color;
  const GoalBar(this.value, this.today, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    final mark = today;
    final showMark = mark != null && mark > 0.02 && mark < 0.995;
    return LayoutBuilder(
      builder: (context, box) => Stack(clipBehavior: Clip.none, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: value, minHeight: 10, color: color, backgroundColor: Palette.soft(context)),
        ),
        if (showMark)
          Positioned(
            left: box.maxWidth * mark - 1.5,
            top: -4,
            bottom: -4,
            child: Container(
              width: 3,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurface,
                borderRadius: BorderRadius.circular(2),
                border: Border.all(color: Palette.card(context), width: 0.5),
              ),
            ),
          ),
      ]),
    );
  }
}

String _statusText(GoalStatus s) => switch (s) {
  GoalStatus.noRitmo => 'No ritmo',
  GoalStatus.umPoucoAtras => 'Um pouco atrás',
  GoalStatus.precisaReforcar => 'Precisa reforçar',
  GoalStatus.concluida => 'Concluída!',
  GoalStatus.pausada => 'Pausada',
  GoalStatus.semPrazo => 'Sem prazo',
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
    pausedUntil: g.pausedIn(d.today.substring(0, 7)) ? g.pause!.until : null,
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
      GoalStatus.noRitmo || GoalStatus.concluida || GoalStatus.semPrazo => Palette.gain(context),
      GoalStatus.umPoucoAtras => Palette.warn(context),
      GoalStatus.precisaReforcar => Palette.loss(context),
      GoalStatus.pausada => Palette.muted(context),
    };
    final gold = Palette.gold(context);
    final part = splitLabel(s, g);
    final owner = [g.isCouple ? 'Casal' : cap(d.person(g.personId ?? d.me.id).name), if (g.secret) switch (revealDay(d, g)) { null => 'secreta 🤫', final day => 'secreta 🤫 até ${dateBr(day).substring(0, 5)}' }, ?part].join(' · ');
    final split = g.isCouple && d.people.length > 1;
    final view = s.viewOf(g);
    final ownView = view == g.currency || (g.currency != 'BRL' && s.rate(g.currency) == null);
    String show(double v, String code) => discreet.value && code != 'BRL' ? '$code ••••' : code == 'BRL' ? money(v) : inCurrency(v, code);
    final target = s.goalTarget(g); // na moeda da meta, com a correção pelo IPCA
    final ipcaBase = s.goalInflationBase(g); // mês dos preços do valor (null: meta sem correção)
    final ipcaNote = ipcaBase == null
        ? ''
        : target > g.target
            ? ' · ${money(g.target)} + IPCA'
            : ' · + IPCA em ${deadlineBr(firstGoalCorrection(ipcaBase))}';
    final hasPhoto = d.photos.containsKey(g.id);
    // nome da meta: em cima da foto (letras brancas) ou no cartão
    Widget titleRow({required bool onPhoto}) {
      final fg = onPhoto ? Colors.white : null;
      return Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: onPhoto ? Colors.white.withValues(alpha: 0.22) : gold.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(15),
            ),
            alignment: Alignment.center,
            child: g.country != null
                ? Text(flagOf(g.country!), style: const TextStyle(fontSize: 26))
                : Icon(goalIcons[g.icon] ?? Icons.savings_outlined, color: onPhoto ? Colors.white : gold),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.name, style: t.titleMedium?.copyWith(color: fg)),
                Text(owner, style: t.bodySmall?.copyWith(color: onPhoto ? Colors.white70 : Palette.muted(context))),
              ],
            ),
          ),
          HelpButton(Topic.meta, color: fg),
          if (g.secret && g.personId == d.me.id)
            IconButton(
              icon: Icon(Icons.redeem, size: 20, color: fg),
              tooltip: 'Revelar a surpresa',
              onPressed: () => revealGoal(context, s, g),
            ),
          if (g.isCouple || g.personId == d.me.id)
            IconButton(
              icon: Icon(Icons.edit_outlined, size: 20, color: fg),
              tooltip: 'Editar meta',
              onPressed: () => showGoalEditor(context, s, g),
            ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // foto do destino como capa, com o nome por cima
          if (hasPhoto)
            GoalPhotoBuilder(
              s,
              g.id,
              builder: (context, photo) => Container(
                height: 140,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: Palette.hero(2), begin: Alignment.topLeft, end: Alignment.bottomRight),
                  image: photo == null ? null : DecorationImage(image: photo, fit: BoxFit.cover),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black.withValues(alpha: 0.05), Colors.black.withValues(alpha: 0.62)],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
                    child: Align(alignment: Alignment.bottomLeft, child: titleRow(onPhoto: true)),
                  ),
                ),
              ),
            ),
          Padding(
          padding: EdgeInsets.fromLTRB(20, hasPhoto ? 14 : 16, 12, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!hasPhoto) ...[titleRow(onPhoto: false), const SizedBox(height: 10)],
              DeadlineSeal(d.today, g, done: p.status == GoalStatus.concluida),
              const SizedBox(height: 14),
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
                                    ? 'de ${show(s.brlToView(g, p.target), view)} · meta em ${show(target, g.currency)}'
                                    : view != 'BRL'
                                    ? 'de ${show(target, view)} · hoje ≈ ${money(p.target)}'
                                    : 'de ${money(target)}$ipcaNote',
                                style: numStyle(t.bodySmall, weight: FontWeight.w400, color: Palette.muted(context)),
                              ),
                            ],
                          ),
                        ),
                        // sem prazo: o selo de cima já diz
                        if (p.status != GoalStatus.semPrazo) ...[
                          const SizedBox(width: 8),
                          Pill(_statusText(p.status), color: color),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    GoalBar(p.pct, p.status == GoalStatus.concluida ? null : p.plannedPct, color),
                    const SizedBox(height: 8),
                    Row(children: [
                      Text('${pct(p.pct)} do caminho', style: numStyle(t.labelMedium, weight: FontWeight.w600, color: Palette.muted(context))),
                      const Spacer(),
                      if (p.status != GoalStatus.concluida && p.plannedPct != null && p.plannedPct! > 0.02 && p.plannedPct! < 0.995) ...[
                        Container(width: 3, height: 12, decoration: BoxDecoration(color: Theme.of(context).colorScheme.onSurface, borderRadius: BorderRadius.circular(2))),
                        const SizedBox(width: 6),
                        Text('esperado hoje: ${pct(p.plannedPct!)}', style: numStyle(t.labelMedium, weight: FontWeight.w400, color: Palette.muted(context))),
                      ],
                    ]),
                    if (p.status == GoalStatus.pausada) ...[
                      const SizedBox(height: 12),
                      _PausedBox(s, g, p),
                    ] else if (p.status == GoalStatus.semPrazo) ...[
                      const SizedBox(height: 12),
                      InfoBox(Icons.lightbulb_outline, _noDeadlineText(s, g), color: gold),
                    ] else if (p.status != GoalStatus.concluida) ...[
                      const SizedBox(height: 12),
                      InfoBox(
                        Icons.lightbulb_outline,
                        p.monthlyNeeded <= 0
                            ? 'Só com o rendimento vocês chegam no prazo.'
                            : split
                            ? 'Para chegar no prazo: ${money(p.monthlyNeeded)} por mês, ou ${money(p.monthlyNeeded / 2)} para cada um.'
                            : 'Para chegar no prazo: ${money(p.monthlyNeeded)} por mês.',
                        color: gold,
                        // atrasada: as saídas (aportar mais, adiar, baratear) com as contas feitas
                        action: p.status == GoalStatus.umPoucoAtras || p.status == GoalStatus.precisaReforcar
                            ? TextButton.icon(
                                onPressed: () => showPlanB(context, s, g),
                                icon: const Icon(Icons.alt_route, size: 18),
                                label: const Text('Ver o Plano B'),
                              )
                            : null,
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
        ]),
      ),
    );
  }
}

/// Meta sem prazo: quando ela chega no ritmo dos últimos 3 meses.
String _noDeadlineText(AppState s, Goal g) {
  final d = s.data!;
  final pace = g.personId == null ? s.recentMonthly.values.fold(0.0, (a, b) => a + b) : s.recentMonthly[g.personId] ?? 0;
  final n = s.paceForecast[g.id];
  final who = g.isCouple && d.people.length > 1 ? 'de vocês' : g.personId == d.me.id ? 'seu' : 'dela';
  if (n == null) {
    if (pace <= 0) return 'Sem prazo: com aportes nos próximos meses, o app mostra quando ela chega.';
    // na divisão por ordem, as metas com prazo enchem antes
    return d.goals.length > 1
        ? 'Sem prazo: no ritmo $who dos últimos 3 meses, as outras metas enchem antes e ela demora mais de 50 anos. '
            'A ordem muda em Divisão do fundo.'
        : 'Sem prazo: no ritmo $who dos últimos 3 meses, ela demora mais de 50 anos.';
  }
  return 'Sem prazo: no ritmo $who dos últimos 3 meses${discreet.value ? '' : ' (${money(pace)} por mês)'}, chega em ${deadlineBr(_plusMonths(d.today, n))}.';
}

/// Meta pausada: quando volta, o que acontece até lá e quanto vai pedir depois; dá para retomar agora.
class _PausedBox extends StatelessWidget {
  final AppState s;
  final Goal g;
  final GoalProgress p;
  const _PausedBox(this.s, this.g, this.p);

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final until = g.pause!.until;
    final split = g.isCouple && d.people.length > 1;
    final after = g.deadline == null || p.monthlyNeeded <= 0
        ? ''
        : ' Quando voltar: ${money(p.monthlyNeeded)} por mês até ${deadlineBr(g.deadline!)}${split ? ', ou ${money(p.monthlyNeeded / 2)} para cada um' : ''}.';
    return InfoBox(
      Icons.pause_circle_outline,
      'Pausada: volta em ${monthName('$until-01')} de ${until.substring(0, 4)}. Até lá, fica com o que já tem, '
      'sai do combinado e o dinheiro novo vai para as outras metas.$after',
      color: Palette.muted(context),
      action: g.isCouple || g.personId == d.me.id
          ? TextButton(
              onPressed: () async {
                final err = await s.run((api) => api.pauseGoal(g.id));
                if (err != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
              },
              child: const Text('Retomar'),
            )
          : null,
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
              child: const Text('Crie a primeira meta do casal, por exemplo uma viagem.'),
            ),
          RevealCard(s), // surpresa revelada nos últimos dias (ideia 138)
          CopomCard(s), // só na semana da reunião do Copom
          CoupleDatesCard(s), // perto do aniversário da outra pessoa ou do de namoro
          if (visible.length > 1) FundSplitCard(s),
          for (final g in visible) GoalCard(s, g),
          SurpriseCard(s), // a outra pessoa tem meta secreta
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: FilledButton.tonalIcon(
              onPressed: () => showGoalEditor(context, s, null),
              icon: const Icon(Icons.add),
              label: const Text('Nova meta'),
            ),
          ),
          WishesCard(s),
          if (visible.isNotEmpty) GoalTimelineCard(s),
          SimulatorCard(s),
        ],
      ),
    );
  }
}

/// Grade de meses de um ano, com setas para trocar o ano. Meses fora de [first]..[last] ficam apagados.
class _MonthGrid extends StatefulWidget {
  final String value, first, last; // AAAA-MM
  final ValueChanged<String> onChanged;
  const _MonthGrid({required this.value, required this.first, required this.last, required this.onChanged});
  @override
  State<_MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<_MonthGrid> {
  late int _year = int.parse(widget.value.substring(0, 4));
  static const _names = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

  @override
  void didUpdateWidget(_MonthGrid old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _year = int.parse(widget.value.substring(0, 4)); // atalho escolhido: mostra o ano dele
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final firstY = int.parse(widget.first.substring(0, 4)), lastY = int.parse(widget.last.substring(0, 4));
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 6, 10),
      decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        Row(children: [
          IconButton(tooltip: 'Ano anterior', onPressed: _year > firstY ? () => setState(() => _year--) : null, icon: const Icon(Icons.chevron_left)),
          Expanded(child: Text('$_year', textAlign: TextAlign.center, style: numStyle(t.titleMedium))),
          IconButton(tooltip: 'Próximo ano', onPressed: _year < lastY ? () => setState(() => _year++) : null, icon: const Icon(Icons.chevron_right)),
        ]),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 2.4,
          children: [
            for (var m = 1; m <= 12; m++)
              Builder(builder: (context) {
                final ym = '$_year-${m.toString().padLeft(2, '0')}';
                final selected = ym == widget.value;
                final enabled = ym.compareTo(widget.first) >= 0 && ym.compareTo(widget.last) <= 0;
                return Material(
                  color: selected ? cs.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: enabled ? () => widget.onChanged(ym) : null,
                    child: Center(
                      child: Text(
                        _names[m - 1],
                        style: t.labelLarge?.copyWith(
                          color: selected ? cs.onPrimary : cs.onSurface.withValues(alpha: enabled ? 1 : 0.3),
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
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
    final goals = d.goals;
    // quando cada meta chega, cada uma com a sua parte do fundo (a divisão escolhida decide quem enche primeiro)
    final sims = s.forecastGoals(_monthly, extra: {d.me.id: _extra});
    final bases = s.forecastGoals(_base);
    final fundNow = s.portfolio?.now().gross ?? 0;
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
          if (goals.isEmpty) const Text('Crie uma meta para ver quando ela seria atingida.'),
          for (final g in goals) ...[
            Text(g.isCouple ? g.name : '${g.name} · ${cap(d.person(g.personId!).name)}', style: t.titleSmall),
            Builder(
              builder: (_) {
                final sim = sims[g.id];
                final base = bases[g.id];
                if (sim == null) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 6, bottom: 12),
                    child: Text('Com esses valores, a meta não é atingida em 50 anos.'),
                  );
                }
                final when = deadlineBr(_plusMonths(d.today, sim));
                final diff = base == null ? null : base - sim;
                final cmp = diff == null || diff == 0
                    ? ''
                    : diff > 0
                    ? ', ${diff == 1 ? '1 mês' : '$diff meses'} antes do ritmo atual'
                    : ', ${-diff == 1 ? '1 mês' : '${-diff} meses'} depois do ritmo atual';
                final proj = project(fundNow, total, i, math.max(sim, 1), extra: _extra).last;
                return Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 12),
                  child: InfoBox(
                    Icons.event_available,
                    sim == 0
                        ? 'Já atingida.'
                        : 'Chega em $when$cmp. Até lá, o fundo terá ${money(proj.total, always: true)}, sendo '
                            '${money(proj.total - proj.invested, always: true)} de rendimento.',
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
  // meta corrigida pelo IPCA: o campo mostra o valor de hoje; salvar sem mexer nele mantém o valor guardado e o mês dele
  // (o texto de abertura sai da meta, não do campo: o campo muda enquanto a pessoa digita)
  late final String _shown = widget.g == null ? '' : widget.s.goalTarget(widget.g!).toStringAsFixed(0);
  late final _target = TextEditingController(text: _shown);
  late bool _inflation = widget.g?.inflationAdjusted ?? false;
  late String _icon = widget.g?.icon ?? 'savings';
  late bool _couple = widget.g?.isCouple ?? true;
  late bool _secret = widget.g?.secret ?? false;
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

  @override
  void dispose() {
    for (final c in [_name, _target, _nights, _people, _lodging, _food, _tours, _flights, _margin]) {
      c.dispose();
    }
    super.dispose();
  }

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

  /// Valor exato de cada campo de dinheiro na última troca de moeda e o texto que ficou no campo:
  /// trocar de bandeira e voltar devolve os números digitados, sem somar arredondamentos.
  final Map<TextEditingController, (double, String)> _exact = {};

  /// Troca a moeda da meta convertendo pela cotação do dia o que já foi digitado (orçamento e valor da meta).
  /// Sem cotação de uma das moedas, os números ficam como estão.
  void _setCurrency(String to) {
    final from = _currency;
    if (to == from) return;
    final rf = widget.s.rate(from), rt = widget.s.rate(to);
    if (rf != null && rt != null && rf > 0 && rt > 0) {
      for (final c in [_lodging, _food, _tours, if (!_useBudget) _target]) {
        final kept = _exact[c];
        final v = kept != null && kept.$2 == c.text ? kept.$1 : (parseCents(c.text) ?? 0) / 100;
        if (v <= 0) continue;
        final (exact, shown) = convertAmount(v, rf, rt, to, ceil: c == _target);
        c.text = _num(shown);
        _exact[c] = (exact, c.text);
      }
    }
    _currency = to;
    _syncTarget();
  }

  /// Recalcula o valor da meta a partir do orçamento (arredonda para cima).
  void _syncTarget() {
    if (!_useBudget) return;
    final total = _budget.total(_rate ?? 0);
    _target.text = total <= 0 ? '' : total.ceil().toString();
  }

  // null: sem prazo
  late String? _deadline = widget.g == null ? _plusMonths(widget.s.data!.today, 12) : widget.g!.deadline;
  late String? _tripDate = widget.g?.tripDate;
  bool get _isTrip => _useBudget || _icon.startsWith('pais:') || _tripDate != null;

  Future<void> _pickTripDate() async {
    final now = parseIso(widget.s.data!.today);
    final last = DateTime.utc(now.year + 10);
    final dl = _deadline ?? _plusMonths(widget.s.data!.today, 12);
    var initial = _tripDate != null ? parseIso(_tripDate!) : DateTime.utc(int.parse(dl.substring(0, 4)), int.parse(dl.substring(5, 7)), 1);
    if (initial.isBefore(now)) initial = now; // data antiga ou começo do mês atual: o calendário abre em hoje
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      helpText: 'Data da ida',
      initialDate: initial,
      firstDate: now,
      lastDate: last,
    );
    if (picked == null) return;
    setState(() {
      _tripDate = isoDate(picked);
      _deadline = _tripDate!.substring(0, 7); // o prazo passa a ser o mês da viagem
      _editMonth = false;
    });
  }

  /// Viagem com data: o mês do prazo fica recolhido (é o mês da ida), mas dá para mudar.
  bool _editMonth = false;

  /// Quanto por mês o prazo escolhido pede, com o que já está guardado e o rendimento.
  String? _effect() {
    final s = widget.s, d = s.data!;
    final c = parseCents(_target.text);
    final rate = _rate;
    if (c == null || c <= 0 || rate == null || rate <= 0) return null;
    final g = widget.g;
    // o que já conta: a parte desta meta no fundo (se ela já existe) + o que está livre no fundo, sem meta
    final split = s.splitAt();
    final owner = _couple ? null : (g?.personId ?? d.me.id);
    var current = owner == null ? split.free : (split.freeByPerson[owner] ?? 0);
    if (g != null) current += s.goalFund(g) + s.purchasedBrl(g) + s.investedFor(g);
    final target = c / 100 * rate;
    if (current >= target) return 'O que já está guardado cobre esta meta.';
    final dl = _deadline;
    if (dl == null) return 'Sem prazo: o cartão mostra quando ela chega, no ritmo dos aportes.';
    final left = math.max(0, monthsUntil(d.today, dl));
    if (left == 0) return 'O prazo é este mês: faltam ${money(target - current)}.';
    final when = deadlineBr(dl);
    final m = monthlyContribution(current, target, left, s.monthlyRate);
    if (m <= 0) return 'Só com o rendimento do que já está guardado, chega lá em $when.';
    return _couple && d.people.length > 1
        ? 'Até $when: ${money(m)} por mês, ou ${money(m / 2)} para cada um.'
        : 'Até $when: ${money(m)} por mês.';
  }

  /// Bloco "Quando": data da ida (viagem) ou mês do prazo, com atalhos e quanto isso pede por mês.
  Widget _whenBlock(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final today = widget.s.data!.today;
    final effect = _effect();
    final grid = _MonthGrid(
      value: _deadline ?? _plusMonths(today, 12),
      first: today.substring(0, 7),
      last: _plusMonths(today, 120),
      onChanged: (m) => setState(() => _deadline = m),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Quando', style: t.labelLarge),
      const SizedBox(height: 8),
      if (_isTrip) ...[
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), alignment: Alignment.centerLeft),
              onPressed: _pickTripDate,
              icon: const Icon(Icons.flight_takeoff),
              label: Text(_tripDate == null ? 'Escolher a data da ida' : 'Ida em ${dateBr(_tripDate!)}'),
            ),
          ),
          if (_tripDate != null) IconButton(tooltip: 'Tirar data', onPressed: () => setState(() => _tripDate = null), icon: const Icon(Icons.close)),
        ]),
        const SizedBox(height: 8),
        if (_tripDate != null && !_editMonth)
          Row(children: [
            Expanded(child: Text('Juntar o dinheiro até ${deadlineBr(_deadline ?? _tripDate!.substring(0, 7))}', style: t.bodyMedium?.copyWith(color: muted))),
            TextButton(onPressed: () => setState(() => _editMonth = true), child: const Text('Mudar')),
          ])
        else ...[
          Text(_tripDate == null ? 'Ainda sem data? Escolha só o mês:' : 'Juntar o dinheiro até:', style: t.bodySmall?.copyWith(color: muted)),
          const SizedBox(height: 6),
          if (_tripDate == null) ...[
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('No mês'), selected: _deadline != null, onSelected: (_) => setState(() => _deadline ??= _plusMonths(today, 12))),
              ChoiceChip(label: const Text('Sem prazo'), selected: _deadline == null, onSelected: (_) => setState(() => _deadline = null)),
            ]),
            const SizedBox(height: 8),
          ],
          if (_deadline != null || _tripDate != null) grid,
        ],
      ] else ...[
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final (n, label) in const [(6, '6 meses'), (12, '1 ano'), (24, '2 anos')])
            ChoiceChip(
              label: Text(label),
              selected: _deadline == _plusMonths(today, n),
              onSelected: (_) => setState(() => _deadline = _plusMonths(today, n)),
            ),
          // "um dia": o cartão mostra quando ela chega no ritmo dos aportes
          ChoiceChip(label: const Text('Sem prazo'), selected: _deadline == null, onSelected: (_) => setState(() => _deadline = null)),
        ]),
        const SizedBox(height: 8),
        if (_deadline != null) grid,
      ],
      if (effect != null) ...[
        const SizedBox(height: 10),
        InfoBox(Icons.lightbulb_outline, effect, color: Palette.gold(context)),
      ],
    ]);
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
                onChanged: (v) => setState(() => _setCurrency(v!)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _target,
                readOnly: _useBudget,
                onChanged: (_) => setState(() {}), // os avisos de quanto por mês e da inflação acompanham o valor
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
              // só meta em reais digitada (com orçamento, o valor já vem das contas da viagem)
              if (_currency == 'BRL' && !_useBudget)
                SwitchListTile(
                  value: _inflation,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Corrigir pela inflação (IPCA)'),
                  subtitle: Text(_inflationNote()),
                  onChanged: (v) => setState(() => _inflation = v),
                ),
              if (_currency != 'BRL')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'O app guarda a meta em $_currency e converte para reais pela cotação do dia, para mostrar quanto falta.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Palette.muted(context)),
                  ),
                ),
              ?_inflationHint(context),
              const SizedBox(height: 16),
              _whenBlock(context),
              const SizedBox(height: 12),
              Text('País da viagem (aparece a bandeira)', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in [brl, ...currencies])
                    ChoiceChip(
                      label: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(c.flag, style: const TextStyle(fontSize: 18)),
                        const SizedBox(width: 6),
                        Text(c.shortCountry),
                      ]),
                      tooltip: c.country,
                      selected: _icon == 'pais:${c.countryCode}',
                      onSelected: (_) => setState(() {
                        _icon = 'pais:${c.countryCode}';
                        _setCurrency(planCurrencyOf(c.code)); // sugere a moeda do país (ou dólar, se a moeda dele perde valor rápido)
                        _name.text = goalNameForCountry(_name.text, c); // o nome acompanha a bandeira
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
              if (!_couple && widget.s.data!.partner != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _secret,
                  onChanged: (v) => setState(() => _secret = v),
                  title: const Text('Meta secreta 🤫'),
                  subtitle: Text('${cap(widget.s.data!.partner!.name)} só vê que existe uma surpresa, sem nome nem valor, até você revelar. Ela fica com o que sobra do seu dinheiro depois das outras metas.'),
                ),
              if (widget.g != null) ...[
                const SizedBox(height: 16),
                GoalPhotoPicker(widget.s, widget.g!.id),
              ],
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
                        final g = widget.g;
                        final adjust = _inflation && _currency == 'BRL' && !_useBudget;
                        // valor sem mexer numa meta já corrigida: guarda o valor e o mês de antes (a correção continua de lá)
                        final keep = adjust && g != null && g.inflationAdjusted && g.currency == 'BRL' && c == parseCents(_shown);
                        _do(
                          () => widget.s.run(
                            (api) => api.saveGoal(
                              id: g?.id,
                              name: _name.text.trim(),
                              icon: _icon,
                              targetCents: keep ? g.targetCents : c,
                              deadline: _deadline,
                              couple: _couple,
                              currency: _currency,
                              budget: _useBudget ? _budget.toJson() : null,
                              tripDate: _tripDate,
                              inflationAdjusted: adjust,
                              inflationSince: !adjust ? null : keep ? widget.s.goalInflationBase(g) : widget.s.data!.today.substring(0, 7),
                              secret: !_couple && _secret,
                            ),
                          ),
                        );
                      },
                child: const Text('Salvar'),
              ),
              if (widget.g != null && widget.s.goalCurrent(widget.g!) < widget.s.goalTargetBrl(widget.g!)) ...[
                const SizedBox(height: 8),
                _pauseButton(context),
              ],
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

  /// Pausar (ou retomar) a meta: fica com o que tem e sai do combinado até voltar.
  Widget _pauseButton(BuildContext context) {
    final s = widget.s, g = widget.g!;
    final paused = g.pausedIn(s.data!.today.substring(0, 7));
    return OutlinedButton.icon(
      onPressed: _busy
          ? null
          : paused
          ? () => _do(() => s.run((api) => api.pauseGoal(g.id)))
          : () async {
              final done = await showGoalPause(context, s, g);
              if (done == true && mounted) Navigator.pop(this.context);
            },
      icon: Icon(paused ? Icons.play_arrow_outlined : Icons.pause_outlined),
      label: Text(paused ? 'Retomar a meta agora' : 'Pausar a meta por um tempo'),
    );
  }

  /// Explicação da correção pelo IPCA: quanto a meta já subiu, se já passou um janeiro, ou quando sobe a primeira vez.
  String _inflationNote() {
    final g = widget.g;
    final base = g == null ? null : widget.s.goalInflationBase(g);
    final f = g == null ? 1.0 : widget.s.goalInflation(g);
    if (g != null && base != null && f > 1) {
      return 'Começou em ${money(g.target)} em ${deadlineBr(base)} e já subiu ${pct(f - 1)} com o IPCA. Todo janeiro sobe de novo.';
    }
    // ao salvar, o valor vale em preços deste mês, a não ser numa meta já corrigida que fica com o valor de antes
    final from = base != null && parseCents(_target.text) == parseCents(_shown) ? base : widget.s.data!.today.substring(0, 7);
    return 'Todo janeiro o valor sobe com a inflação do ano que acabou, para a meta continuar comprando o mesmo. '
        'A primeira vez é em janeiro de ${firstGoalCorrection(from).substring(0, 4)}.'; // por extenso: "jan/2028" quebrava na barra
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
                onPressed: () => setState(() => _setCurrency(plan)),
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
