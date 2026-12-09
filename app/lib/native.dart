import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config.dart';

/// Ponte com o Android: lembrete mensal e atualização do APK.
class Native {
  static const _ch = MethodChannel('fundo/native');
  static bool get available => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Agenda (ou cancela) o lembrete mensal no dia escolhido, às 9h.
  static Future<bool> setReminder({required bool on, required int day}) async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('setReminder', {'on': on, 'day': day}) ?? false;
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

  static Future<Map<String, dynamic>> appInfo() async {
    if (!available) return {'version': 'web', 'abi': ''};
    return (await _ch.invokeMapMethod<String, dynamic>('appInfo')) ?? {};
  }

  static Future<Map<String, dynamic>?> latestRelease() => _ch.invokeMapMethod<String, dynamic>('checkUpdate', {'repo': updateRepo});
  static Future<String> download(String url) async => (await _ch.invokeMethod<String>('downloadUpdate', {'url': url}))!;
  static Future<String> install(String path) async => await _ch.invokeMethod<String>('installUpdate', {'path': path}) ?? 'needPermission';
  static Future<void> openInstallPermission() => _ch.invokeMethod('openInstallPermission');
}
