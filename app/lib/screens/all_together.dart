import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../chart.dart';
import '../investments.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Um ponto no fim de cada mês, do mês de [from] até hoje (o mês de hoje termina hoje).
List<String> monthEnds(String from, String today) {
  final f = parseIso(from), end = parseIso(today);
  final out = <String>[];
  for (var y = f.year, m = f.month;; m++) {
    final last = DateTime.utc(y, m + 1, 0);
    out.add(last.isAfter(end) ? today : isoDate(last));
    if (!last.isBefore(end)) break;
  }
  return out;
}

/// Tudo junto, mês a mês: o fundo (Tesouro Reserva), os outros investimentos e a soma, de uma pessoa ou do casal.
/// null sem outros investimentos (aí o gráfico seria o mesmo do fundo).
({List<Snapshot> total, List<Snapshot> fund, List<Snapshot> others})? allTogether(AppState s, {int? personId}) {
  final p = s.portfolio, inv = s.investments, d = s.data;
  if (p == null || inv == null || d == null) return null;
  final mine = [for (final i in inv.list) if (personId == null || i.personId == personId) i];
  if (mine.isEmpty) return null;
  final dates = [
    for (final m in p.movements) if (personId == null || m.personId == personId) m.date,
    for (final i in mine) ...inv.movesOf(i).map((m) => m.date),
  ];
  if (dates.isEmpty) return null;
  final earliest = dates.reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
  // os dados do app começam em 2026: o que já existia antes entra como o ponto de partida
  final first = earliest.compareTo(invFirstDay) < 0 ? invFirstDay : earliest;
  final points = monthEnds(first, d.today);
  final fund = [for (final x in points) p.snapshot(x, personId: personId)];
  final others = [for (final x in points) inv.totalAt(x, personId: personId)];
  return (total: [for (var k = 0; k < points.length; k++) addSnapshots(fund[k], others[k])], fund: fund, others: others);
}

/// Gráfico com tudo junto: o fundo embaixo, os outros investimentos em cima, e o topo é o total.
class AllTogetherCard extends StatelessWidget {
  final AppState s;
  final int? personId; // null: o casal
  const AllTogetherCard(this.s, {super.key, this.personId});

  @override
  Widget build(BuildContext context) {
    final a = allTogether(s, personId: personId);
    if (a == null) return const SizedBox.shrink();
    return SectionCard(
      title: 'Tudo junto',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'O fundo e os outros investimentos${personId == null ? ' de vocês' : ''}, um em cima do outro: o topo é o total.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Palette.muted(context)),
        ),
        const SizedBox(height: 10),
        EvolutionChart(
          a.total,
          kind: TrailKind.together,
          color: Palette.fundLayer(context),
          layers: [
            ChartLayer(personId == null ? 'Fundo do casal' : 'Fundo', Palette.fundLayer(context), a.fund),
            // "Outros": o texto de cima já diz que são os outros investimentos, e no celular o nome longo era cortado
            ChartLayer('Outros', Palette.othersLayer(context), a.others),
          ],
        ),
      ]),
    );
  }
}
