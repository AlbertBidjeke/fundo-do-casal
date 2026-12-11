import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'business_days.dart';
import 'calc.dart';
import 'currency.dart';
import 'destination.dart';
import 'fund_split.dart';
import 'inflation.dart';
import 'investments.dart';
import 'model.dart';
import 'native.dart';
import 'plan.dart';
import 'since_last.dart';

/// Preferência local: notificação do resumo do mês (ligada por padrão).
const summaryPrefKey = 'resumo_mensal';

/// Último mês (AAAA-MM) em que eu aportei ou registrei que pulei: o lembrete desse mês não precisa tocar.
String? lastDoneMonth(AppData d) {
  String? last;
  for (final m in d.movements) {
    if (m.personId != d.me.id || m.type == MoveType.saque) continue;
    final ym = m.date.substring(0, 7);
    if (last == null || ym.compareTo(last) > 0) last = ym;
  }
  return last;
}

/// Estado do app: dados do servidor + cálculos prontos para as telas.
class AppState extends ChangeNotifier {
  final api = Api();
  AppData? data;
  Portfolio? portfolio;
  SelicIndex? selic;
  Investments? investments;
  /// Novidades da outra pessoa desde a última vez que o app abriu (calculadas uma vez, ao abrir).
  SinceLast? sinceLast;
  bool loading = false;
  String? error;
  bool loggedOut = false;

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final d = await api.load();
      await _loadGoalViews();
      data = d;
      selic = SelicIndex(d.selic);
      portfolio = Portfolio(d.movements, selic!, d.today);
      _splits.clear();
      investments = Investments(d.investments, d.invMoves, d.selic, selic!, d.today, rate);
      yearChangeVsUsd
        ..clear()
        ..addAll(d.yearVsUsd);
      unawaited(saveOfflineCopy(d)); // conversor e dicas do país sem internet
      updateDestination(d); // cores do destino perto da viagem
      await Native.setReminder(on: d.me.reminderOn, day: d.me.reminderDay, doneMonth: lastDoneMonth(d), dates: reminderDates(d.today, d.me.reminderDay));
      await Native.setSummary(on: (await SharedPreferences.getInstance()).getBool(summaryPrefKey) ?? true);
      await Native.setDeadlines(nativeDeadlines(d));
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await logout(revoke: false);
        return;
      }
      error = e.message;
    } catch (e) {
      error = 'Algo deu errado: $e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> logout({bool revoke = true}) async {
    await api.logout(revoke: revoke);
    await Native.setReminder(on: false, day: 1);
    await Native.setSummary(on: false);
    await Native.setDeadlines(const []);
    data = null;
    portfolio = null;
    _splits.clear();
    investments = null;
    sinceLast = null;
    loggedOut = true;
    notifyListeners();
  }

  /// Executa uma alteração no servidor e recarrega os dados.
  Future<String?> run(Future<void> Function(Api api) action) async {
    try {
      await action(api);
      await refresh();
      return null;
    } on ApiError catch (e) {
      if (e.unauthorized) await logout(revoke: false);
      return e.message;
    }
  }

  double get monthlyRate => selic?.expectedMonthlyRate() ?? 0.0;

  /// Valor que já conta para uma meta: a parte dela no fundo + o que já foi comprado para ela
  /// + os outros investimentos marcados para ela.
  double goalCurrent(Goal g) => goalFund(g) + purchasedBrl(g) + investedFor(g);

  /// Como o fundo se divide entre as metas (escolha do casal; padrão: por ordem de prazo).
  SplitConfig get splitConfig => SplitConfig.parse(data?.config['divisao_metas']);

  final Map<String, FundSplit> _splits = {};

  /// Metas na divisão do fundo em [date], com o que cada uma ainda precisa vir do fundo
  /// (o alvo menos o que já foi comprado e os outros investimentos dela). Em datas passadas, metas criadas depois ficam de fora.
  List<SplitGoal> splitGoals(String date) {
    final d = data;
    if (d == null) return const [];
    final today = date.compareTo(d.today) >= 0;
    final until = today ? null : date;
    return [
      for (final g in d.goals)
        if (today || g.createdOn.isEmpty || g.createdOn.compareTo(date) <= 0)
          SplitGoal(g.id, g.personId, g.deadline, math.max(0.0, goalTargetBrl(g) - purchasedBrl(g, until: until) - investedFor(g, until: until))),
    ];
  }

  /// Dinheiro de cada pessoa no fundo em [date].
  Map<int, double> fundPools(String date) => {
    for (final p in data?.people ?? const <Person>[]) p.id: portfolio?.snapshot(date, personId: p.id).gross ?? 0,
  };

  /// Divisão do fundo entre as metas em [date] (hoje, se omitido).
  FundSplit splitAt([String? date]) {
    final at = date ?? data?.today ?? '';
    return _splits[at] ??= splitFund(splitGoals(at), fundPools(at), splitConfig);
  }

  /// Parte do fundo que conta para a meta (hoje, ou em [at]).
  double goalFund(Goal g, {String? at}) => splitAt(at).of(g.id);

  /// Em quantos meses cada meta chega, com cada pessoa aportando [monthly] por mês (id → valor) e o [extra] de agora.
  Map<int, int?> forecastGoals(Map<int, double> monthly, {Map<int, double> extra = const {}}) {
    final d = data;
    if (d == null) return const {};
    return forecastSplit(splitGoals(d.today), fundPools(d.today), monthly, monthlyRate, splitConfig, extra: extra);
  }

  /// Quanto o fundo do casal (ou o dinheiro da dona da meta, se ela for de uma pessoa) precisa ter para a parte da meta
  /// ficar completa, mantendo a divisão escolhida. null se a meta não recebe nada do fundo (0% na divisão por porcentagem).
  double? fundLevelFor(Goal g) {
    final d = data;
    if (d == null) return null;
    final goals = splitGoals(d.today);
    final mine = goals.where((x) => x.id == g.id).firstOrNull;
    if (mine == null || mine.need <= 0) return null;
    final pools = fundPools(d.today), cfg = splitConfig;
    final owner = g.personId;
    final now = owner == null ? pools.values.fold(0.0, (a, b) => a + b) : (pools[owner] ?? 0);
    Map<int, double> at(double v) {
      if (owner != null) return {...pools, owner: v};
      if (now <= 0) return {for (final k in pools.keys) k: v / math.max(1, pools.length)};
      return pools.map((k, x) => MapEntry(k, x * v / now));
    }
    bool full(double v) => splitFund(goals, at(v), cfg).of(g.id) >= mine.need - 0.01;
    var hi = math.max(now, mine.need) * 2 + 1;
    while (!full(hi)) {
      hi *= 2;
      if (hi > 1e10) return null;
    }
    var lo = 0.0;
    for (var k = 0; k < 60; k++) {
      final mid = (lo + hi) / 2;
      if (full(mid)) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return hi;
  }

  /// Outros investimentos marcados para a meta, pelo valor de hoje (ou de [until]).
  double investedFor(Goal g, {String? until}) {
    final inv = investments, d = data;
    if (inv == null || d == null) return 0;
    return inv.totalAt(until ?? d.today, goalId: g.id).gross;
  }

  /// Patrimônio de uma pessoa (ou do casal): Tesouro Reserva + outros investimentos.
  double wealth({int? personId}) => (portfolio?.now(personId: personId).gross ?? 0) + (investments?.totalAt(data?.today ?? '', personId: personId).gross ?? 0);

  /// Calcula as novidades da outra pessoa ao abrir o app e guarda o ponto de agora.
  /// Novidades ainda não dispensadas continuam no cartão (a tela reabre depois que o app tranca por inatividade).
  Future<void> checkSinceLast() async {
    if (data == null) return;
    final fresh = await computeSinceLast(this), old = sinceLast;
    if (fresh != null) sinceLast = old == null ? fresh : SinceLast(old.since, [...fresh.lines, ...old.lines]);
    notifyListeners();
  }

  void dismissSinceLast() {
    sinceLast = null;
    notifyListeners();
  }

  /// Compras da meta em reais (até [until], se informado). Na moeda da meta, pela cotação de hoje, como o alvo.
  double purchasedBrl(Goal g, {String? until}) {
    final d = data;
    if (d == null) return 0;
    var sum = 0.0;
    for (final p in d.purchases) {
      if (p.goalId != g.id || (until != null && p.date.compareTo(until) > 0)) continue;
      sum += p.currency == g.currency && g.currency != 'BRL' ? p.value * (rate(g.currency) ?? 0) : p.brl;
    }
    return sum;
  }

  /// Reais por 1 unidade da moeda (1 para BRL; null se ainda não há cotação).
  double? rate(String code) => code == 'BRL' ? 1 : data?.rates[code];

  /// Mês (AAAA-MM) dos preços do valor de uma meta corrigida pelo IPCA (meta antiga, sem ele: o mês em que foi
  /// criada); null se a meta não é corrigida.
  String? goalInflationBase(Goal g) => !g.inflationAdjusted || g.currency != 'BRL'
      ? null
      : g.inflationSince ?? (g.createdOn.length >= 7 ? g.createdOn.substring(0, 7) : null);

  /// Quanto a meta subiu com o IPCA (1: sem correção, ou ainda nenhum janeiro desde que o valor foi digitado).
  double goalInflation(Goal g) {
    final d = data, since = goalInflationBase(g);
    return d == null || since == null ? 1 : goalInflationFactor(since: since, today: d.today, ipca: d.ipca);
  }

  /// Valor da meta na moeda dela, já com a correção pelo IPCA.
  double goalTarget(Goal g) => correctedCents(g.targetCents, goalInflation(g)) / 100;

  /// Valor da meta convertido para reais pela cotação de hoje.
  double goalTargetBrl(Goal g) => goalTarget(g) * (rate(g.currency) ?? 1);

  /// Moeda em que cada meta aparece na tela (escolha de cada um, guardada no celular). Padrão: a moeda da meta.
  final Map<int, String> _goalViews = {};
  static const _goalViewsKey = 'ver_metas_em';

  Future<void> _loadGoalViews() async {
    final raw = (await SharedPreferences.getInstance()).getString(_goalViewsKey);
    if (raw == null) return;
    try {
      _goalViews
        ..clear()
        ..addAll((jsonDecode(raw) as Map).map((k, v) => MapEntry(int.parse('$k'), '$v')));
    } catch (_) {}
  }

  /// Moeda de visualização da meta (cai para reais se a moeda escolhida estiver sem cotação).
  String viewOf(Goal g) {
    final c = _goalViews[g.id] ?? g.currency;
    return rate(c) == null ? 'BRL' : c;
  }

  Future<void> setGoalView(Goal g, String code) async {
    if (code == g.currency) {
      _goalViews.remove(g.id);
    } else {
      _goalViews[g.id] = code;
    }
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_goalViewsKey, jsonEncode(_goalViews.map((k, v) => MapEntry('$k', v))));
  }

  /// Valor em reais convertido para a moeda de visualização da meta.
  double brlToView(Goal g, double brl) {
    final r = rate(viewOf(g)) ?? 1;
    return r <= 0 ? brl : brl / r;
  }
  /// Valor que contava para a meta em [date]: a parte dela no fundo naquele dia + compras + outros investimentos.
  double goalValueAt(Goal g, String date) => goalFund(g, at: date) + purchasedBrl(g, until: date) + investedFor(g, until: date);
}
