import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'config.dart';
import 'currency.dart';
import 'model.dart';

class ApiError implements Exception {
  final int status;
  final String message;
  const ApiError(this.status, this.message);
  bool get unauthorized => status == 401;
  @override
  String toString() => message;
}

/// Conversa com o servidor. A sessão fica guardada criptografada no celular.
class Api {
  static const _storage = FlutterSecureStorage();
  static const _key = 'sessao';
  String? _token;

  Future<bool> loadSession() async {
    _token = await _storage.read(key: _key);
    return _token != null;
  }

  Future<void> _save(String token) async {
    _token = token;
    await _storage.write(key: _key, value: token);
  }

  /// Sai deste aparelho: cancela a sessão no servidor (se houver internet) e apaga a do celular.
  Future<void> logout({bool revoke = true}) async {
    if (revoke && _token != null) {
      try {
        await _send('POST', '/auth/sair', {});
      } catch (_) {/* sem internet: a sessão vence sozinha depois de 180 dias sem uso */}
    }
    _token = null;
    await _storage.delete(key: _key);
  }

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final uri = Uri.parse('$apiBase$path');
    final headers = {
      'Content-Type': 'application/json',
      'X-Aparelho': 'Fundo do Casal (Android)',
      if (_token != null) 'Authorization': 'Bearer $_token',
    };
    final req = http.Request(method, uri)..headers.addAll(headers);
    if (body != null) req.body = jsonEncode(body);
    late http.Response res;
    try {
      res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 20)));
    } catch (_) {
      throw const ApiError(0, 'Sem conexão com o servidor. Confira a internet e tente de novo.');
    }
    final text = utf8.decode(res.bodyBytes);
    final data = text.isEmpty ? null : jsonDecode(text);
    if (res.statusCode >= 400) {
      throw ApiError(res.statusCode, (data is Map ? data['erro'] : null) ?? 'Erro ${res.statusCode}');
    }
    return data;
  }

  Future<void> loginCode(String code) async {
    final r = await _send('POST', '/auth/convite', {'codigo': code});
    await _save(r['token'] as String);
  }

  Future<void> loginDev(String email) async {
    final r = await _send('POST', '/auth/dev', {'email': email});
    await _save(r['token'] as String);
  }

  Future<AppData> load() async => AppData.fromJson(await _send('GET', '/dados') as Map<String, dynamic>);

  Future<void> addMovement({required MoveType type, required String date, int cents = 0, String origin = 'manual', String? note}) =>
      _send('POST', '/movimentos', {'tipo': type.name, 'data': date, 'valor_centavos': cents, 'origem': origin, 'obs': note});

  Future<void> editMovement(int id, {required MoveType type, required String date, int cents = 0, String? note}) =>
      _send('PUT', '/movimentos/$id', {'tipo': type.name, 'data': date, 'valor_centavos': cents, 'obs': note});

  Future<void> deleteMovement(int id) => _send('DELETE', '/movimentos/$id');

  Future<void> saveGoal({
    int? id,
    required String name,
    required String icon,
    required int targetCents,
    required String deadline,
    required bool couple,
    String currency = 'BRL',
    Map<String, dynamic>? budget,
    String? tripDate,
  }) =>
      _send(id == null ? 'POST' : 'PUT', id == null ? '/metas' : '/metas/$id', {
        'nome': name,
        'icone': icon,
        'alvo_centavos': targetCents,
        'prazo': deadline,
        'dono': couple ? 'casal' : 'eu',
        'moeda': currency,
        'orcamento': budget,
        'ida': tripDate,
      });

  /// Compra da viagem (nova ou editada). [body] já no formato do servidor.
  Future<void> savePurchase(int? id, Map<String, dynamic> body) => _send(id == null ? 'POST' : 'PUT', id == null ? '/compras' : '/compras/$id', body);
  Future<void> deletePurchase(int id) => _send('DELETE', '/compras/$id');

  /// Extrato do banco ou da B3: novos aportes/saques e registros a confirmar (só data, tipo e valor).
  Future<void> importStatement(String source, List<Map<String, Object?>> fresh, List<Map<String, Object?>> confirm) =>
      _send('POST', '/importar', {'fonte': source, 'novos': fresh, 'confirmar': confirm});

  /// Plano de compra de moeda da meta (null apaga o plano).
  Future<void> saveCurrencyPlan(int goalId, CurrencyPlan? plan) => _send('PUT', '/metas/$goalId/plano', {'plano': plan?.toJson()});

  /// Checklist da viagem: novos itens (um ou vários), marcar/desmarcar, editar e apagar.
  Future<void> addChecklist(int goalId, List<(String, String?)> items) => _send('POST', '/checklist', {
        'meta_id': goalId,
        'itens': [for (final (item, deadline) in items) {'item': item, 'prazo': deadline}],
      });
  Future<void> updateChecklist(int id, {String? item, String? deadline, bool clearDeadline = false, bool? done}) => _send('PUT', '/checklist/$id', {
        'item': ?item,
        if (deadline != null || clearDeadline) 'prazo': deadline,
        'feito': ?done,
      });
  Future<void> deleteChecklist(int id) => _send('DELETE', '/checklist/$id');

  /// Outros investimentos (novo ou editado) e os registros de cada um. [body] já no formato do servidor.
  Future<void> saveInvestment(int? id, Map<String, dynamic> body) =>
      _send(id == null ? 'POST' : 'PUT', id == null ? '/investimentos' : '/investimentos/$id', body);
  Future<void> deleteInvestment(int id) => _send('DELETE', '/investimentos/$id');
  Future<void> saveInvMove({required int investmentId, int? id, required Map<String, dynamic> body}) =>
      _send(id == null ? 'POST' : 'PUT', id == null ? '/investimentos/$investmentId/movimentos' : '/inv-movimentos/$id', body);
  Future<void> deleteInvMove(int id) => _send('DELETE', '/inv-movimentos/$id');

  /// Cotações com médias e os últimos 90 dias (rota pública do servidor).
  Future<Quotes> quotes() async => Quotes.fromJson(await _send('GET', '/cotacoes') as Map<String, dynamic>);

  Future<void> deleteGoal(int id) => _send('DELETE', '/metas/$id');

  Future<void> updateMe({String? name, int? reminderDay, bool? reminderOn, List<int>? quickCents}) => _send('PUT', '/me', {
        'nome': ?name,
        'dia_lembrete': ?reminderDay,
        'lembrete_ativo': ?reminderOn,
        'valores_rapidos': ?quickCents,
      });
}
