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
import 'focus.dart';
import 'fund_split.dart';
import 'home_widget.dart';
import 'inflation.dart';
import 'investments.dart';
import 'model.dart';
import 'native.dart';
import 'plan.dart';
import 'since_last.dart';
import 'theme.dart';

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
/// Prévia de um saque: quanto sai do fundo, o imposto, quanto a pessoa tem e as metas que atrasam
/// (id → meses até chegar antes e depois; null: mais de 50 anos).
class WithdrawPreview {
  final double gross, tax, available;
  final Map<int, (int?, int?)> delays;
  const WithdrawPreview(this.gross, this.tax, this.available, this.delays);
  double get net => gross - tax;
}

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
      Palette.choose(personColorKeys([for (final p in d.people) p.color])); // a cor que cada um escolheu
      selic = SelicIndex(d.selic);
      portfolio = Portfolio(d.movements, selic!, d.today);
      _splits.clear();
      _paceForecast = null;
      investments = Investments(d.investments, d.invMoves, d.selic, selic!, d.today, rate);
      yearChangeVsUsd
        ..clear()
        ..addAll(d.yearVsUsd);
      unawaited(saveOfflineCopy(d)); // conversor e dicas do país sem internet
      if (!_focusLoaded) {
        _focusLoaded = true;
        unawaited(loadFocusPrefs()); // Selic esperada pelo mercado, direto do Banco Central
      }
      updateDestination(d); // cores do destino perto da viagem
      await Native.setReminder(on: d.me.reminderOn, day: d.me.reminderDay, doneMonth: lastDoneMonth(d), dates: reminderDates(d.today, d.me.reminderDay));
      await Native.setSummary(on: (await SharedPreferences.getInstance()).getBool(summaryPrefKey) ?? true);
      // vencimento só do que ainda tem dinheiro (resgatado antes, sem aviso)
      await Native.setDeadlines(nativeDeadlines(d, open: (i) => (investments?.valueAt(i, d.today).gross ?? 0) > 0.005));
      await Native.setWidget(homeWidgetData(this)); // contagem da viagem e % da meta, sem valores
      unawaited(_syncPartnerNews());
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
    await Native.setWidget(const {});
    await Native.setPartnerNews(null); // o servidor também apaga o link ao sair
    await (await SharedPreferences.getInstance()).remove(_newsLinkedKey);
    data = null;
    portfolio = null;
    _splits.clear();
    _paceForecast = null;
    investments = null;
    sinceLast = null;
    loggedOut = true;
    notifyListeners();
  }

  /// Avisos do casal no celular ("Ela guardou dinheiro 💜"): ligados por padrão.
  static const partnerNewsKey = 'avisos_casal';
  static const _newsLinkedKey = 'avisos_casal_em';

  Future<bool> partnerNewsOn() async => (await SharedPreferences.getInstance()).getBool(partnerNewsKey) ?? true;

  Future<void> setPartnerNews(bool on) async {
    await (await SharedPreferences.getInstance()).setBool(partnerNewsKey, on);
    await _syncPartnerNews();
  }

  /// Liga ou desliga o link dos avisos. Ligado, troca o link uma vez por semana (se o celular perdeu o link, volta).
  Future<void> _syncPartnerNews() async {
    if (!Native.available || data?.partner == null) return;
    final p = await SharedPreferences.getInstance();
    final on = p.getBool(partnerNewsKey) ?? true;
    final linked = p.getString(_newsLinkedKey);
    try {
      if (on && (linked == null || DateTime.now().difference(DateTime.parse(linked)).inDays >= 7)) {
        await Native.setPartnerNews(await api.createNotifyLink());
        await p.setString(_newsLinkedKey, DateTime.now().toIso8601String());
      } else if (!on && linked != null) {
        await Native.setPartnerNews(null);
        await p.remove(_newsLinkedKey);
        await api.deleteNotifyLink();
      }
    } catch (_) {/* sem internet: tenta de novo na próxima vez que os dados carregarem */}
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

  /// Rendimento mensal das projeções: o da Selic de hoje ou, se o casal escolheu, o da Selic que o mercado espera
  /// para os próximos 2 anos (Boletim Focus).
  double get monthlyRate => (useFocus ? focusMonthlyRate : null) ?? todayMonthlyRate;

  /// Rendimento mensal com a Selic de hoje (média dos últimos 21 dias úteis).
  double get todayMonthlyRate => selic?.expectedMonthlyRate() ?? 0.0;

  /// Selic esperada pelo mercado (Boletim Focus), buscada pelo celular. null: ainda não buscou ou sem internet.
  FocusSelic? focus;

  /// As projeções usam a Selic do Focus (escolha guardada no celular).
  bool useFocus = false;
  static const _useFocusKey = 'projecao_focus';
  bool _focusLoaded = false;

  double? get focusMonthlyRate {
    final f = focus, d = data;
    return f == null || d == null ? null : f.monthlyRate(d.today.substring(0, 7));
  }

  /// Escolhe a Selic das projeções: a de hoje ou a do Focus.
  Future<void> setUseFocus(bool on) async {
    useFocus = on;
    _paceForecast = null;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_useFocusKey, on);
  }

  /// Lê a escolha e o Focus guardados e busca o Focus novo no Banco Central (no máximo a cada 12 horas).
  Future<void> loadFocusPrefs() async {
    useFocus = (await SharedPreferences.getInstance()).getBool(_useFocusKey) ?? false;
    focus = await loadFocus();
    _paceForecast = null;
    notifyListeners();
    final fresh = await refreshFocus();
    if (fresh != null && fresh.date != focus?.date) {
      focus = fresh;
      _paceForecast = null;
      notifyListeners();
    }
  }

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
          SplitGoal(
            g.id,
            g.personId,
            g.deadline ?? noDeadline,
            math.max(0.0, goalTargetBrl(g) - purchasedBrl(g, until: until) - investedFor(g, until: until)),
            pausedFrom: g.pause?.since,
            pausedUntil: g.pause?.until,
            pausedCap: (g.pause?.cents ?? 0) / 100,
            secret: g.secret,
          ),
    ];
  }

  /// Dinheiro de cada pessoa no fundo em [date].
  Map<int, double> fundPools(String date) => {
    for (final p in data?.people ?? const <Person>[]) p.id: portfolio?.snapshot(date, personId: p.id).gross ?? 0,
  };

  /// Divisão do fundo entre as metas em [date] (hoje, se omitido).
  FundSplit splitAt([String? date]) {
    final at = date ?? data?.today ?? '';
    return _splits[at] ??= splitFund(splitGoals(at), fundPools(at), splitConfig, month: at.length >= 7 ? at.substring(0, 7) : null);
  }

  /// Parte do fundo que conta para a meta (hoje, ou em [at]).
  double goalFund(Goal g, {String? at}) => splitAt(at).of(g.id);

  /// Em quantos meses cada meta chega, com cada pessoa aportando [monthly] por mês (id → valor) e o [extra] de agora.
  /// [rate]: rendimento mensal (padrão: o das projeções).
  Map<int, int?> forecastGoals(Map<int, double> monthly, {Map<int, double> extra = const {}, int maxMonths = 600, double? rate}) {
    final d = data;
    if (d == null) return const {};
    return forecastSplit(splitGoals(d.today), fundPools(d.today), monthly, rate ?? monthlyRate, splitConfig,
        extra: extra, maxMonths: maxMonths, start: d.today.substring(0, 7));
  }

  /// "E se a gente tirar?": sacar [gross] reais hoje do dinheiro de [personId] no fundo. Imposto das parcelas mais
  /// antigas primeiro e, no ritmo dos últimos 3 meses, as metas que mudam de mês (antes → depois).
  WithdrawPreview withdrawPreview(double gross, int personId) {
    final d = data!;
    final available = portfolio?.now(personId: personId).gross ?? 0;
    final take = math.min(gross, available);
    final tax = portfolio?.withdrawTax(take, personId: personId) ?? 0;
    final before = paceForecast;
    final after = forecastGoals(recentMonthly, extra: {personId: -take});
    return WithdrawPreview(take, tax, available, {
      for (final g in d.goals)
        if (before[g.id] != after[g.id]) g.id: (before[g.id], after[g.id]),
    });
  }

  /// A divisão do fundo daqui a [months] meses, com cada pessoa aportando [monthly] por mês.
  /// [rate]: rendimento mensal da conta (padrão: o das projeções).
  FundSplit splitInMonths(int months, Map<int, double> monthly, {double? rate}) {
    final d = data;
    if (d == null) return const FundSplit({}, {});
    return splitAfter(splitGoals(d.today), fundPools(d.today), monthly, rate ?? monthlyRate, splitConfig, months, start: d.today.substring(0, 7));
  }

  /// Quanto cada pessoa aportou por mês, em média, nos últimos 3 meses (o mês atual conta).
  Map<int, double> get recentMonthly {
    final d = data;
    if (d == null) return const {};
    return {for (final p in d.people) p.id: recentPace(d.movements, d.today, personId: p.id)};
  }

  Map<int, int?>? _paceForecast;

  /// Em quantos meses cada meta chega no ritmo dos últimos 3 meses (null: não chega em 50 anos).
  Map<int, int?> get paceForecast => _paceForecast ??= forecastGoals(recentMonthly);

  Map<int, int?>? _otherOf, _otherForecast;

  /// O mesmo que [paceForecast], com a outra Selic: a de hoje se as projeções usam o Focus, e vice-versa (ideia 139).
  /// null: o celular ainda não tem o Focus.
  Map<int, int?>? get otherRateForecast {
    final focus = focusMonthlyRate;
    if (focus == null) return null;
    final base = paceForecast;
    if (!identical(_otherOf, base)) {
      _otherOf = base;
      _otherForecast = forecastGoals(recentMonthly, rate: useFocus ? todayMonthlyRate : focus);
    }
    return _otherForecast;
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
    bool full(double v) => splitFund(goals, at(v), cfg, month: d.today.substring(0, 7)).of(g.id) >= mine.need - 0.01;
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
