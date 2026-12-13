import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config.dart';

/// Ponte com o Android: lembrete mensal e atualização do APK.
class Native {
  static const _ch = MethodChannel('fundo/native');
  static bool get available => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Agenda (ou cancela) o lembrete mensal no dia escolhido, às 9h.
  /// [doneMonth] (AAAA-MM): último mês em que a pessoa aportou ou registrou que pulou; nesse mês o lembrete não toca.
  /// [dates] (AAAA-MM-DD): as próximas datas, já calculadas (dia útil sem fim de semana e feriado); o celular agenda a próxima.
  static Future<bool> setReminder({required bool on, required int day, String? doneMonth, List<String> dates = const []}) async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('setReminder', {'on': on, 'day': day, 'feito': doneMonth, 'datas': dates}) ?? false;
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

  /// Avisos do casal: o celular consulta o link [url] algumas vezes por dia e avisa quando a outra pessoa guarda
  /// dinheiro ou manda carinho (sem valores). null desliga. Devolve false se o Android não deixou notificar.
  static Future<bool> setPartnerNews(String? url) async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('setPartnerNews', {'url': url}) ?? false;
  }

  /// Abre um link (http/https) no navegador. Fora do Android devolve false (o app copia o link).
  static Future<bool> openUrl(String url) async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
  }

  /// Prazos da viagem: cancelamento grátis e tarefas do checklist (3 dias antes) e o dia de comprar moeda do plano.
  /// Só o tipo e a descrição, sem valores.
  static Future<void> setDeadlines(List<Map<String, Object?>> list) async {
    if (!available) return;
    await _ch.invokeMethod<bool>('setDeadlines', {'lista': list});
  }

  /// Widget da tela inicial: o nome da viagem (ou da meta), a data da ida ou o mês do prazo e a % da meta.
  /// Sem valores. Vazio: o widget convida a abrir o app.
  static Future<void> setWidget(Map<String, Object?> data) async {
    if (!available) return;
    await _ch.invokeMethod<bool>('setWidget', data);
  }

  /// Atalho do ícone que abriu o app: "aporte", "moeda", "conversor" ou null. (consome o aviso)
  static Future<String?> openedFromShortcut() async {
    if (!available) return null;
    return await _ch.invokeMethod<String>('openedFromShortcut');
  }

  /// Extrato que outro app compartilhou com este (nome e conteúdo), ou null. (consome o aviso)
  /// Dá erro (PlatformException) se o arquivo não puder ser lido.
  static Future<(String, Uint8List)?> openedWithFile() async {
    if (!available) return null;
    final m = await _ch.invokeMapMethod<String, dynamic>('openedWithFile');
    if (m == null) return null;
    return ('${m['nome']}', m['bytes'] as Uint8List);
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
