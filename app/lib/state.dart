import 'package:flutter/foundation.dart';

import 'api.dart';
import 'calc.dart';
import 'model.dart';
import 'native.dart';

/// Estado do app: dados do servidor + cálculos prontos para as telas.
class AppState extends ChangeNotifier {
  final api = Api();
  AppData? data;
  Portfolio? portfolio;
  SelicIndex? selic;
  bool loading = false;
  String? error;
  bool loggedOut = false;

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final d = await api.load();
      data = d;
      selic = SelicIndex(d.selic);
      portfolio = Portfolio(d.movements, selic!, d.today);
      await Native.setReminder(on: d.me.reminderOn, day: d.me.reminderDay);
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
    data = null;
    portfolio = null;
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

  /// Valor atual que conta para uma meta (do casal ou de uma pessoa).
  double goalCurrent(Goal g) => portfolio?.now(personId: g.personId).gross ?? 0;

  /// Reais por 1 unidade da moeda (1 para BRL; null se ainda não há cotação).
  double? rate(String code) => code == 'BRL' ? 1 : data?.rates[code];

  /// Valor da meta convertido para reais pela cotação de hoje.
  double goalTargetBrl(Goal g) => g.target * (rate(g.currency) ?? 1);
  double goalValueAt(Goal g, String date) => portfolio?.snapshot(date, personId: g.personId).gross ?? 0;
}
