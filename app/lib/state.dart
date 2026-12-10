import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'calc.dart';
import 'currency.dart';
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
      investments = Investments(d.investments, d.invMoves, d.selic, selic!, d.today, rate);
      yearChangeVsUsd
        ..clear()
        ..addAll(d.yearVsUsd);
      await Native.setReminder(on: d.me.reminderOn, day: d.me.reminderDay, doneMonth: lastDoneMonth(d));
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

  /// Valor que já conta para uma meta: o que está no fundo + o que já foi comprado para ela
  /// + os outros investimentos marcados para ela.
  double goalCurrent(Goal g) => (portfolio?.now(personId: g.personId).gross ?? 0) + purchasedBrl(g) + investedFor(g);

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

  /// Valor da meta convertido para reais pela cotação de hoje.
  double goalTargetBrl(Goal g) => g.target * (rate(g.currency) ?? 1);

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
  double goalValueAt(Goal g, String date) =>
      (portfolio?.snapshot(date, personId: g.personId).gross ?? 0) + purchasedBrl(g, until: date) + investedFor(g, until: date);
}
