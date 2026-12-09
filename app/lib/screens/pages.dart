import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../help.dart';
import '../model.dart';
import '../state.dart';
import '../widgets.dart';
import 'aporte_sheet.dart';
import 'goals.dart';

/// Tela de uma pessoa (Eu ou a outra pessoa do casal).
class PersonPage extends StatelessWidget {
  final AppState s;
  final Person person;
  const PersonPage(this.s, this.person, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, p = s.portfolio!;
    final mine = person.id == d.me.id;
    final now = p.now(personId: person.id);
    final moves = d.movements.where((m) => m.personId == person.id).toList().reversed.toList();
    final streak = p.streak(personId: person.id);
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        SectionCard(
          title: mine ? 'Minha carteira' : 'Carteira de ${person.name}',
          trailing: const HelpButton(Topic.tesouroReserva),
          child: SummaryGrid(now),
        ),
        if (streak > 0) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Align(alignment: Alignment.centerLeft, child: StreakChip(streak, ''))),
        SectionCard(title: 'Evolução patrimonial', child: EvolutionChart(p.monthly(personId: person.id))),
        SectionCard(
          title: 'Registros',
          trailing: const HelpButton(Topic.estimado),
          child: moves.isEmpty
              ? Text(mine ? 'Nenhum aporte ainda. Toque em "Registrar" para começar.' : '${person.name} ainda não registrou aportes.')
              : Column(children: [
                  for (final m in moves.take(24))
                    MovementTile(m, onTap: mine ? () => showMovementEditor(context, s, m) : null),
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
    final cs = Theme.of(context).colorScheme;
    final fund = p.fund();
    final now = p.now();
    final streak = p.streak(both: true, people: d.people.map((e) => e.id).toList());
    final goals = d.goals.where((g) => g.isCouple).toList();
    final firstDate = p.movements.where((m) => m.type == MoveType.aporte).map((m) => m.date).firstOrNull;
    final colors = [cs.primary, cs.tertiary, cs.secondary];
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        SectionCard(
          title: 'Fundo do casal',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stat('Valor da fatia', discreet.value ? 'R\$ ••••' : money4(fund.shareValue), big: true, topic: Topic.fatia,
                example: discreet.value || fund.totalShares <= 0
                    ? null
                    : 'Hoje cada R\$ 1,00 que vocês colocaram${firstDate == null ? '' : ' desde ${dateBr(firstDate)}'} vale ${money4(fund.shareValue)}.'),
            const SizedBox(height: 16),
            SummaryGrid(now),
          ]),
        ),
        if (fund.total > 0)
          SectionCard(
            title: 'Quanto é de cada um',
            child: Column(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 14,
                  child: Row(children: [
                    for (var i = 0; i < d.people.length; i++)
                      if (fund.pct(d.people[i].id) > 0) Expanded(flex: (fund.pct(d.people[i].id) * 1000).round(), child: Container(color: colors[i % colors.length])),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < d.people.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(backgroundColor: colors[i % colors.length], radius: 8),
                  title: Text(d.people[i].id == d.me.id ? '${d.people[i].name} (você)' : d.people[i].name),
                  subtitle: Text('${(fund.byPerson[d.people[i].id]?.shares ?? 0).toStringAsFixed(2).replaceAll('.', ',')} fatias'),
                  trailing: Text('${money(fund.byPerson[d.people[i].id]?.value ?? 0)}\n${pct(fund.pct(d.people[i].id))}', textAlign: TextAlign.right),
                ),
            ]),
          ),
        if (streak > 0) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Align(alignment: Alignment.centerLeft, child: StreakChip(streak, 'com os dois'))),
        SectionCard(title: 'Evolução patrimonial do casal', child: EvolutionChart(p.monthly())),
        for (final g in goals) GoalCard(s, g),
        SectionCard(
          title: 'Últimos registros',
          child: d.movements.isEmpty
              ? const Text('Nenhum registro ainda.')
              : Column(children: [
                  for (final m in d.movements.reversed.take(8)) MovementTile(m, who: d.person(m.personId).name),
                ]),
        ),
      ]),
    );
  }
}
