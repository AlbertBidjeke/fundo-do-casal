// O que o widget da tela inicial do Android mostra. Sem valores: só o nome, a data e a % da meta.
import 'dart:math' as math;

import 'calc.dart';
import 'destination.dart';
import 'format.dart';
import 'model.dart';
import 'state.dart';

/// A próxima viagem (minha ou do casal; a mais perto que ainda não acabou) ou, sem viagem, a meta do casal de prazo
/// mais perto que ainda falta: o nome, a data da ida (só quando está marcada; o celular conta os dias) ou o mês do
/// prazo, e quanto da meta já está guardado, em %. Vazio sem meta.
Map<String, Object?> homeWidgetData(AppState s) {
  final d = s.data;
  if (d == null) return const {};
  bool mine(Goal g) => g.isCouple || g.personId == d.me.id;
  Goal? trip;
  var best = 1 << 30;
  for (final g in d.goals) {
    if (!mine(g) || (g.tripDate == null && g.budget == null && g.country == null)) continue;
    if (g.tripDate == null && g.deadline == null) continue; // sem data nem prazo: não tem o que contar
    final days = daysBetween(d.today, tripStart(g));
    if (days + (g.budget?.nights ?? 7) < 0) continue; // já voltaram
    if (days < best) {
      trip = g;
      best = days;
    }
  }
  final month = d.today.substring(0, 7);
  final open = [
    for (final g in d.goals)
      if (g.isCouple && g.deadline != null && g.deadline!.compareTo(month) >= 0 && !g.pausedIn(month) && s.goalCurrent(g) < s.goalTargetBrl(g)) g,
  ]..sort((a, b) => a.deadline!.compareTo(b.deadline!));
  final g = trip ?? open.firstOrNull;
  if (g == null) return const {};
  final target = s.goalTargetBrl(g);
  final pct = target <= 0 ? 100 : math.min(100, math.max(0, (s.goalCurrent(g) / target * 100).floor()));
  return {
    'nome': g.name,
    'viagem': trip != null,
    if (g.tripDate != null) 'data': g.tripDate,
    if (g.tripDate == null && g.deadline != null) 'quando': deadlineBr(g.deadline!),
    'pct': pct,
  };
}
