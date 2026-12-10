import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config.dart';

/// Ponte com o Android: lembrete mensal e atualização do APK.
class Native {
  static const _ch = MethodChannel('fundo/native');
  static bool get available => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Agenda (ou cancela) o lembrete mensal no dia escolhido, às 9h.
  /// [doneMonth] (AAAA-MM): último mês em que a pessoa aportou ou registrou que pulou; nesse mês o lembrete não toca.
  static Future<bool> setReminder({required bool on, required int day, String? doneMonth}) async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('setReminder', {'on': on, 'day': day, 'feito': doneMonth}) ?? false;
  }

  /// O app foi aberto pela notificação do lembrete? (consome o aviso)
  static Future<bool> openedFromReminder() async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('openedFromReminder') ?? false;
  }

  /// Moedas com aviso: o celular confere uma vez por dia (às 10h) e avisa se alguma ficou abaixo da média de 1 ano.
  /// Devolve false se o Android não deixou mostrar notificações.
  static Future<bool> setCurrencyAlerts(List<String> codes) async {
    if (!available) return true;
    return await _ch.invokeMethod<bool>('setCurrencyAlerts', {'codes': codes, 'api': apiBase}) ?? false;
  }

  /// Resumo do mês: notificação no dia 1, às 9h30 (sem valores na tela bloqueada).
  static Future<bool> setSummary({required bool on}) async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('setSummary', {'on': on}) ?? false;
  }

  /// Prazos da viagem: cancelamento grátis e tarefas do checklist (3 dias antes) e o dia de comprar moeda do plano.
  /// Só o tipo e a descrição, sem valores.
  static Future<void> setDeadlines(List<Map<String, Object?>> list) async {
    if (!available) return;
    await _ch.invokeMethod<bool>('setDeadlines', {'lista': list});
  }

  /// Atalho do ícone que abriu o app: "aporte", "moeda" ou null. (consome o aviso)
  static Future<String?> openedFromShortcut() async {
    if (!available) return null;
    return await _ch.invokeMethod<String>('openedFromShortcut');
  }

  /// O app foi aberto pela notificação do resumo? (consome o aviso)
  static Future<bool> openedFromSummary() async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('openedFromSummary') ?? false;
  }

  static Future<Map<String, dynamic>> appInfo() async {
    if (!available) return {'version': 'web', 'abi': ''};
    return (await _ch.invokeMapMethod<String, dynamic>('appInfo')) ?? {};
  }

  static Future<Map<String, dynamic>?> latestRelease() => _ch.invokeMapMethod<String, dynamic>('checkUpdate', {'repo': updateRepo});
  static Future<String> download(String url) async => (await _ch.invokeMethod<String>('downloadUpdate', {'url': url}))!;
  static Future<String> install(String path) async => await _ch.invokeMethod<String>('installUpdate', {'path': path}) ?? 'needPermission';
  static Future<void> openInstallPermission() => _ch.invokeMethod('openInstallPermission');
}
