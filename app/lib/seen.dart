// O que já foi aberto neste celular (resumo do mês, retrospectiva do ano, virada do mês): a bolinha na aba Casal e o
// "Novo" no atalho somem depois de abrir. Só guarda o mês e o ano, sem valores.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Seen extends ChangeNotifier {
  static const _summaryKey = 'resumo_visto', _reviewKey = 'retrospectiva_vista', _turnKey = 'virada_feita', _medalsKey = 'medalhas_vistas';
  String _summary = ''; // último resumo do mês aberto (AAAA-MM)
  String _turn = ''; // última virada do mês feita ou dispensada (AAAA-MM)
  int _review = 0; // última retrospectiva aberta (ano)
  Set<String>? _medals; // medalhas já vistas na aba Desafios (null: antes da primeira vez)
  bool _loaded = false; // antes de ler o celular, nada é novidade (a bolinha não pisca ao abrir o app)

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _summary = prefs.getString(_summaryKey) ?? '';
    _review = prefs.getInt(_reviewKey) ?? 0;
    _turn = prefs.getString(_turnKey) ?? '';
    _medals = prefs.getStringList(_medalsKey)?.toSet();
    _loaded = true;
    notifyListeners();
  }

  /// O resumo do mês [ym] (AAAA-MM) ainda não foi aberto.
  bool newSummary(String ym) => _loaded && _summary.compareTo(ym) < 0;

  /// A retrospectiva de [year] ainda não foi aberta.
  bool newReview(int year) => _loaded && _review < year;

  /// A virada para o mês [ym] (AAAA-MM) ainda não foi feita nem dispensada.
  bool newTurn(String ym) => _loaded && _turn.compareTo(ym) < 0;

  /// Fez (ou dispensou) a virada para [ym].
  Future<void> doneTurn(String ym) async {
    if (_turn.compareTo(ym) >= 0) return;
    _turn = ym;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_turnKey, ym);
  }

  /// Abriu o resumo de [ym]. Abrir um mês mais antigo não apaga a novidade do mais novo.
  Future<void> openedSummary(String ym) async {
    if (_summary.compareTo(ym) >= 0) return;
    _summary = ym;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_summaryKey, ym);
  }

  /// Medalhas ganhas que ainda não foram vistas na aba Desafios. Antes da primeira vez nenhuma é novidade (quem atualiza
  /// o app não recebe uma bolinha pelas medalhas que já tinha).
  Set<String> freshMedals(Iterable<String> won) => !_loaded || _medals == null ? {} : won.where((id) => !_medals!.contains(id)).toSet();

  bool newMedals(Iterable<String> won) => freshMedals(won).isNotEmpty;

  /// Ainda não guardou nenhuma medalha como vista neste celular.
  bool get medalsUnset => _loaded && _medals == null;

  /// Viu as medalhas [won] (ou guarda as atuais, na primeira vez, sem bolinha).
  Future<void> sawMedals(Iterable<String> won) async {
    if (!_loaded) return;
    final all = {...?_medals, ...won};
    if (_medals != null && all.length == _medals!.length) return;
    _medals = all;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setStringList(_medalsKey, all.toList());
  }

  /// Abriu a retrospectiva de [year].
  Future<void> openedReview(int year) async {
    if (_review >= year) return;
    _review = year;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt(_reviewKey, year);
  }
}

final seen = Seen();
