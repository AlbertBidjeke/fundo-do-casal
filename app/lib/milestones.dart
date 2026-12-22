// Marcos do casal: valor do fundo, quanto já rendeu, meses seguidos, trilhas de 12 meses e caminho das metas.
// Tudo calculado no celular a partir dos registros; o app só lembra quais já comemorou.

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calc.dart';
import 'format.dart';
import 'model.dart';
import 'state.dart';

class Milestone {
  final String id;
  final String title, detail;
  final IconData icon;
  /// Quando foi atingido (fim do mês em que aconteceu, ou hoje).
  final String date;
  const Milestone(this.id, this.title, this.detail, this.icon, this.date);

  /// No modo discreto, os marcos que dizem quanto dinheiro há saem sem o valor.
  bool get _money => id.startsWith('valor:') || id.startsWith('rendeu:');
  String titleFor({required bool discreet}) => !discreet || !_money ? title : id.startsWith('valor:') ? 'Marco do fundo' : 'Marco do rendimento';
  String detailFor({required bool discreet}) =>
      !discreet || !_money ? detail : id.startsWith('valor:') ? 'O fundo do casal chegou a um novo patamar.' : 'O rendimento chegou a um novo patamar.';
}

class NextMilestone {
  final String title;
  final double progress; // 0..1
  final String hint;
  /// Quando chega lá no ritmo dos últimos 3 meses ("fevereiro"), ou null sem esse ritmo.
  final String? when;
  const NextMilestone(this.title, this.progress, this.hint, [this.when]);
}

class MilestoneBoard {
  final List<Milestone> done; // do mais antigo ao mais novo
  final NextMilestone? next;
  const MilestoneBoard(this.done, this.next);
}

const _valueSteps = <double>[500, 1000, 2500, 5000, 10000, 25000, 50000, 100000, 250000, 500000, 1000000];
const _earnSteps = <double>[10, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 25000];
const _streakSteps = [3, 6, 12, 18, 24, 36, 48, 60];
const _goalSteps = [25, 50, 75, 100];

/// "R$ 2,5 mil", "R$ 500", "R$ 1 milhão".
String roundMoney(double v) {
  if (v >= 1000000) return 'R\$ ${_fmt(v / 1000000)} ${v >= 2000000 ? 'milhões' : 'milhão'}';
  if (v >= 1000) return 'R\$ ${_fmt(v / 1000)} mil';
  return 'R\$ ${v.toStringAsFixed(0)}';
}

String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll('.', ',');

MilestoneBoard milestones(AppState s) {
  final d = s.data, p = s.portfolio;
  if (d == null || p == null) return const MilestoneBoard([], null);
  final months = p.monthly(); // um ponto por fim de mês, o último é hoje
  final done = <Milestone>[];
  if (months.isEmpty) return MilestoneBoard(done, NextMilestone('R\$ 500 juntos', 0, 'Faça o primeiro aporte para começar.'));

  // valor do fundo
  for (final step in _valueSteps) {
    final hit = months.where((m) => m.gross >= step).firstOrNull;
    if (hit == null) break;
    done.add(Milestone('valor:${step.toInt()}', '${roundMoney(step)} juntos', 'O fundo do casal passou de ${roundMoney(step)}.', Icons.savings, hit.date));
  }
  // rendimento acumulado
  for (final step in _earnSteps) {
    final hit = months.where((m) => m.earnings >= step).firstOrNull;
    if (hit == null) break;
    done.add(Milestone('rendeu:${step.toInt()}', 'Rendeu ${roundMoney(step)}', 'O dinheiro de vocês já trabalhou ${roundMoney(step)} sozinho.', Icons.trending_up, hit.date));
  }
  // meses seguidos (os dois aportando)
  final people = d.people.map((e) => e.id).toList();
  if (people.length > 1) {
    final reached = <int>{};
    for (final m in months) {
      final n = p.streak(both: true, people: people, asOf: m.date);
      for (final step in _streakSteps) {
        if (n >= step && reached.add(step)) {
          done.add(Milestone('seguidos:$step', '$step meses seguidos', 'Vocês dois aportaram $step meses sem falhar.', Icons.local_fire_department, m.date));
        }
      }
    }
  }
  // trilha de 12 meses do gráfico: completa quando o 12º mês termina, e a do ano seguinte começa
  for (var year = 1; months.length > 12 * year; year++) {
    done.add(Milestone(
      'trilha:$year',
      year == 1 ? 'Trilha de 12 meses completa' : 'Trilha do $yearº ano completa',
      'Vocês encheram as 12 colunas do $yearº ano. Agora começa a trilha do ${year + 1}º.',
      Icons.workspace_premium,
      months[12 * year - 1].date,
    ));
  }
  // caminho das metas (pela cotação de hoje, nas metas em outra moeda)
  for (final g in d.goals) {
    final target = s.goalTargetBrl(g);
    if (target <= 0) continue;
    final mine = g.isCouple ? months : p.monthly(personId: g.personId);
    final start = g.createdOn.isEmpty ? '' : g.createdOn.substring(0, 7);
    for (final step in _goalSteps) {
      // a parte da meta no fundo em cada fim de mês (cada meta tem a sua), mais compras e outros investimentos
      final hit = mine
          .where((m) => m.date.substring(0, 7).compareTo(start) >= 0 && s.goalValueAt(g, m.date) >= target * step / 100)
          .firstOrNull;
      if (hit == null) break;
      done.add(Milestone(
        'meta:${g.id}:$step',
        step == 100 ? '${g.name}: chegou!' : '${g.name}: $step%',
        step == 100 ? 'A meta ${g.name} foi alcançada.' : 'Já é $step% do caminho até ${g.name}.',
        step == 100 ? Icons.emoji_events : Icons.flag,
        hit.date,
      ));
    }
  }
  // o último é o que a comemoração mostra em destaque: no mesmo dia, meta alcançada, depois trilha completa, depois o resto
  int rank(Milestone m) => m.id.startsWith('meta:') && m.id.endsWith(':100') ? 2 : m.id.startsWith('trilha:') ? 1 : 0;
  done.sort((a, b) => a.date != b.date ? a.date.compareTo(b.date) : rank(a).compareTo(rank(b)));

  // próximo marco de valor
  final now = months.last.gross;
  final nextStep = _valueSteps.where((v) => v > now).firstOrNull;
  final next = nextStep == null
      ? null
      : NextMilestone(
          '${roundMoney(nextStep)} juntos',
          (now / nextStep).clamp(0, 1).toDouble(),
          'Faltam ${money(nextStep - now)}',
          reachMonth(d.today, now, nextStep, recentPace(d.movements, d.today), s.monthlyRate),
        );
  return MilestoneBoard(done, next);
}

/// Mês em que o fundo chega em [target] com [pace] de aportes por mês e o rendimento [rate]: "fevereiro", ou
/// "fevereiro de 2028" a partir de 12 meses. null sem ritmo ou se passa de 10 anos.
String? reachMonth(String today, double now, double target, double pace, double rate) {
  if (pace <= 0) return null;
  final n = monthsToReach(now, target, pace, rate);
  if (n == null || n > 120) return null;
  final t = parseIso(today);
  final at = isoDate(DateTime.utc(t.year, t.month + n, 1));
  return n <= 11 ? monthName(at) : '${monthName(at)} de ${at.substring(0, 4)}';
}

const _seenKey = 'marcos_vistos';

/// Marcos novos desde a última vez. Na primeira vez só guarda os atuais, sem comemorar o passado.
Future<List<Milestone>> newMilestones(AppState s) async {
  final ready = readyMilestones(milestones(s).done, s.data?.movements ?? const []);
  final prefs = await SharedPreferences.getInstance();
  final seen = prefs.getStringList(_seenKey);
  final ids = ready.map((m) => m.id).toList();
  await prefs.setStringList(_seenKey, {...?seen, ...ids}.toList());
  if (seen == null) return [];
  return ready.where((m) => !seen.contains(m.id)).toList();
}

/// Marcos que já dá para comemorar. Um aporte programado ainda "a confirmar" pode não ter saído no banco: o que foi
/// atingido a partir da data dele espera a confirmação (nem comemora nem fica marcado como visto).
List<Milestone> readyMilestones(List<Milestone> done, List<Movement> moves) {
  String? first;
  for (final m in moves) {
    if (m.pending && (first == null || m.date.compareTo(first) < 0)) first = m.date;
  }
  return first == null ? done : done.where((m) => m.date.compareTo(first!) < 0).toList();
}

/// Marcos atingidos dentro de um mês (AAAA-MM).
List<Milestone> milestonesIn(AppState s, String ym) => milestones(s).done.where((m) => m.date.startsWith(ym)).toList();

/// Último dia do mês [ym] (AAAA-MM), sem passar de hoje.
String monthEnd(String ym, String today) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7));
  final end = isoDate(DateTime.utc(y, m + 1, 0));
  return end.compareTo(today) > 0 ? today : end;
}
