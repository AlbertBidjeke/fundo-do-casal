import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../chart.dart';
import '../format.dart';
import '../help.dart';
import '../inflation.dart';
import '../model.dart';
import '../since_last.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'all_together.dart';
import 'aporte_sheet.dart';
import 'cartela_card.dart';
import 'conquistas_cards.dart';
import 'couple_goals_cards.dart' show RevealCard;
import 'challenges.dart';
import 'couple_cards.dart';
import 'goals.dart';
import 'investments.dart';
import 'love.dart';
import 'month_turn.dart';
import 'programado_card.dart';
import 'readjust_card.dart';
import 'stale_card.dart';
import 'summary_sheet.dart';
import 'year_review.dart';

String _saqueLabel(Movement m) {
  var n = m.note?.trim() ?? '';
  // saque automático de uma compra da viagem: o que importa é o item (o gráfico encurta se não couber)
  const trip = 'Compra da viagem: ';
  if (n.startsWith(trip)) n = n.substring(trip.length).trim();
  return n.isEmpty ? 'Saque' : 'Saque · $n';
}

/// Saques marcados no gráfico, no dia em que aconteceram.
List<ChartMark> chartSaques(AppData d, {int? personId}) => [
  for (final m in d.movements)
    if (m.type == MoveType.saque && (personId == null || m.personId == personId)) ChartMark(m.date, _saqueLabel(m)),
];

/// Meta mais próxima (do casal ou da pessoa) para desenhar no gráfico, com o ritmo dos últimos 3 meses.
ChartGoal? chartGoal(AppState s, {int? personId}) {
  final d = s.data!;
  final month = d.today.substring(0, 7);
  final list = d.goals.where((g) => (personId == null ? g.isCouple : g.personId == personId) && g.deadline != null && g.deadline!.compareTo(month) > 0 && !g.pausedIn(month))
      .toList()
    ..sort((a, b) => a.deadline!.compareTo(b.deadline!));
  final pace = recentPace(d.movements, d.today, personId: personId);
  for (final g in list) {
    // a linha fica onde o fundo (ou o dinheiro da pessoa) precisa chegar para a parte desta meta ficar completa,
    // contando as metas que enchem antes dela
    final level = s.fundLevelFor(g);
    if (level != null && level > 0) return ChartGoal(g.name, level, g.deadline!, pace, s.monthlyRate);
  }
  return null;
}

/// Posição da pessoa no cadastro (define a cor dela).
int personIndex(AppData d, int id) => d.people.indexWhere((p) => p.id == id).clamp(0, 99);

/// Aba Carteiras: a minha e a da outra pessoa, com a escolha em cima. Sem a outra pessoa, só a minha.
class WalletsPage extends StatelessWidget {
  final AppState s;
  final Person shown;
  final ValueChanged<bool> onPick; // true: a carteira da outra pessoa
  const WalletsPage(this.s, this.shown, this.onPick, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final partner = d.partner;
    // trocar de pessoa abre a carteira dela do começo (rolagem e gráfico)
    final page = KeyedSubtree(key: ValueKey(shown.id), child: PersonPage(s, shown));
    if (partner == null) return page;
    Widget dot(Person p) => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: Palette.person(context, personIndex(d, p.id)), shape: BoxShape.circle),
    );
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, icon: dot(d.me), label: const Text('Eu')),
              ButtonSegment(value: true, icon: dot(partner), label: Text(cap(partner.name), overflow: TextOverflow.ellipsis)),
            ],
            selected: {shown.id == partner.id},
            onSelectionChanged: (v) => onPick(v.first),
          ),
        ),
      ),
      Expanded(child: page),
    ]);
  }
}

/// Carteira de uma pessoa (a minha ou a da outra pessoa do casal).
class PersonPage extends StatelessWidget {
  final AppState s;
  final Person person;
  const PersonPage(this.s, this.person, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, p = s.portfolio!;
    final mine = person.id == d.me.id;
    final idx = personIndex(d, person.id);
    final now = p.now(personId: person.id);
    final moves = d.movements.where((m) => m.personId == person.id).toList().reversed.toList();
    final streak = p.streak(personId: person.id);
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 104), children: [
        if (mine) StaleDataCard(s), // Selic, IPCA ou cotações parados: desde quando
        if (mine) AnniversaryCard(s), // na semana em que o fundo faz anos
        if (mine) MonthTurnPrompt(s), // do dia 1 ao 10: a virada do mês em 3 passos
        if (mine) SinceLastCard(s),
        if (mine) LoveCard(s), // carinhos recebidos e o aporte da outra pessoa esperando um
        if (mine) RevealCard(s), // surpresa revelada nos últimos dias (ideia 138)
        if (mine) PendingAportesCard(s),
        HeroCard(now, gradient: Palette.hero(idx), title: mine ? 'MINHA CARTEIRA · TESOURO RESERVA' : 'CARTEIRA DE ${person.name.toUpperCase()}'),
        if (streak > 0) StreakChip(streak, ''),
        if (mine) ReadjustCard(s), // só em janeiro e fevereiro
        OtherInvestmentsCard(s, person),
        SectionCard(
          title: 'Evolução patrimonial',
          child: EvolutionChart(
            p.monthly(personId: person.id),
            color: Palette.person(context, idx),
            marks: chartSaques(d, personId: person.id),
            goal: chartGoal(s, personId: person.id),
          ),
        ),
        AllTogetherCard(s, personId: person.id), // só com outros investimentos
        SectionCard(
          title: 'Registros',
          trailing: const HelpButton(Topic.estimado),
          child: moves.isEmpty
              ? Text(mine ? 'Nenhum aporte ainda. Toque em "Registrar" para começar.' : '${cap(person.name)} ainda não registrou aportes.')
              : Column(children: [
                  for (final m in moves.take(24)) ...[
                    MovementTile(m, onTap: mine ? () => showMovementEditor(context, s, m) : null),
                    ReactionBar(s, m),
                  ],
                  if (moves.length > 24) Padding(padding: const EdgeInsets.all(8), child: Text('+ ${moves.length - 24} registros mais antigos')),
                ]),
        ),
      ]),
    );
  }
}

/// Tela do fundo do casal.
class CouplePage extends StatelessWidget {
  final AppState s;
  const CouplePage(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, p = s.portfolio!;
    final t = Theme.of(context).textTheme;
    final fund = p.fund();
    final now = p.now();
    final goals = d.goals.where((g) => g.isCouple).toList();
    final firstDate = p.movements.where((m) => m.type == MoveType.aporte).map((m) => m.date).firstOrNull;
    final soft = Colors.white.withValues(alpha: 0.72);
    final shareExample = discreet.value || fund.totalShares <= 0
        ? null
        : 'Hoje cada R\$ 1,00 que vocês colocaram${firstDate == null ? '' : ' desde ${dateBr(firstDate)}'} vale ${money4(fund.shareValue)}.';

    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 104), children: [
        StaleDataCard(s),
        AnniversaryCard(s),
        HeroCard(
          now,
          gradient: Palette.couple,
          title: 'FUNDO DO CASAL',
          extra: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => showHelp(context, Topic.fatia, example: shareExample),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(Icons.pie_chart_outline, size: 18, color: soft),
                const SizedBox(width: 8),
                Text('Valor da fatia', style: t.bodyMedium?.copyWith(color: soft)),
                const SizedBox(width: 4),
                Icon(Icons.help_outline, size: 14, color: soft),
                const Spacer(),
                Text(discreet.value ? 'R\$ ••••' : money4(fund.shareValue), style: numStyle(t.titleMedium, color: Colors.white)),
              ]),
            ),
          ),
        ),
        CombinadoCard(s),
        YearReviewTile(s), // de 15 de dezembro ao fim de janeiro
        SummaryTile(s),
        MonthTurnTile(s),
        WealthCard(s),
        if (fund.total > 0)
          SectionCard(
            title: 'Quanto é de cada um',
            child: Column(children: [
              Row(children: [
                for (var i = 0; i < d.people.length; i++)
                  if (fund.pct(d.people[i].id) > 0)
                    Expanded(
                      flex: (fund.pct(d.people[i].id) * 1000).round(),
                      child: Container(
                        height: 12,
                        margin: EdgeInsets.only(right: i < d.people.length - 1 ? 3 : 0),
                        decoration: BoxDecoration(color: Palette.person(context, i), borderRadius: BorderRadius.circular(99)),
                      ),
                    ),
              ]),
              const SizedBox(height: 12),
              for (var i = 0; i < d.people.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    PersonAvatar(d.people[i].name, Palette.person(context, i)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.people[i].id == d.me.id ? '${cap(d.people[i].name)} (você)' : cap(d.people[i].name),
                            style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                        Text('${(fund.byPerson[d.people[i].id]?.shares ?? 0).toStringAsFixed(2).replaceAll('.', ',')} fatias',
                            style: numStyle(t.bodySmall, weight: FontWeight.w400, color: Palette.muted(context))),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(money(fund.byPerson[d.people[i].id]?.value ?? 0), style: numStyle(t.bodyLarge)),
                      Text(pct(fund.pct(d.people[i].id)), style: numStyle(t.bodySmall, weight: FontWeight.w500, color: Palette.person(context, i))),
                    ]),
                  ]),
                ),
            ]),
          ),
        Builder(builder: (context) {
          final base = p.monthly();
          final layers = d.people.length < 2
              ? const <ChartLayer>[]
              : [
                  for (var k = 0; k < d.people.length; k++)
                    ChartLayer(cap(d.people[k].name), Palette.person(context, k), alignTo(base, p.monthly(personId: d.people[k].id))),
                ];
          return SectionCard(
            title: 'Evolução patrimonial do casal',
            child: EvolutionChart(
              base,
              color: Theme.of(context).colorScheme.primary,
              layers: layers,
              marks: chartSaques(d),
              goal: chartGoal(s),
              // a distância entre o fundo e esta linha é o ganho acima da inflação, em reais
              inflation: inflationLine([for (final b in base) b.date], p.movements, d.ipca),
            ),
          );
        }),
        InflationCard(s), // logo abaixo do gráfico: o dinheiro cresceu mais que os preços?
        AllTogetherCard(s), // o fundo e os outros investimentos no mesmo gráfico
        for (final g in goals) GoalCard(s, g),
        SectionCard(
          title: 'Últimos registros',
          child: d.movements.isEmpty
              ? const Text('Nenhum registro ainda.')
              : Column(children: [
                  for (final m in d.movements.reversed.take(8)) ...[
                    MovementTile(m, who: cap(d.person(m.personId).name), whoColor: Palette.person(context, personIndex(d, m.personId))),
                    ReactionBar(s, m),
                  ],
                ]),
        ),
      ]),
    );
  }
}

/// Aba Desafios: o que o casal faz para guardar e o que já conquistou (sequência, calendário de aportes, desafio do
/// mês, 52 semanas, cartela, medalhas, recordes e marcos). O dinheiro e os relatórios dele (resumo do mês, retrospectiva, inflação)
/// ficam na aba Casal.
class ChallengesPage extends StatelessWidget {
  final AppState s;
  const ChallengesPage(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, p = s.portfolio!;
    final streak = p.streak(both: true, people: d.people.map((e) => e.id).toList());
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 104), children: [
        if (streak > 0) StreakChip(streak, 'juntos'),
        AportesCalendarCard(s),
        ChallengeCard(s),
        WeeksCard(s),
        CartelaCard(s),
        MedalsCard(s),
        RecordsCard(s),
        MilestonesCard(s),
      ]),
    );
  }
}
