import 'dart:convert';
import 'dart:typed_data';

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

  /// Pedido com o corpo em bytes (foto) ou que devolve bytes. Mesmo login e mesmos erros do [_send].
  Future<http.Response> _raw(String method, String path, {Uint8List? body, String? type}) async {
    final req = http.Request(method, Uri.parse('$apiBase$path'))
      ..headers.addAll({
        'X-Aparelho': 'Fundo do Casal (Android)',
        if (_token != null) 'Authorization': 'Bearer $_token',
        'Content-Type': ?type,
      });
    if (body != null) req.bodyBytes = body;
    late http.Response res;
    try {
      res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 40)));
    } catch (_) {
      throw const ApiError(0, 'Sem conexão com o servidor. Confira a internet e tente de novo.');
    }
    if (res.statusCode >= 400) {
      Object? data;
      try {
        data = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {}
      throw ApiError(res.statusCode, (data is Map ? data['erro'] as String? : null) ?? 'Erro ${res.statusCode}');
    }
    return res;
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

  /// Devolve o id do registro criado.
  Future<int?> addMovement({required MoveType type, required String date, int cents = 0, String origin = 'manual', String? note}) async =>
      ((await _send('POST', '/movimentos', {'tipo': type.name, 'data': date, 'valor_centavos': cents, 'origem': origin, 'obs': note})) as Map?)?['id']
          as int?;

  /// Aporte programado conferido no banco: deixa de ficar "a confirmar".
  Future<void> confirmMovement(int id) => _send('POST', '/movimentos/$id/confirmar', {});

  /// Aporte programado no banco: o servidor registra sozinho no [day] de cada mês.
  Future<void> saveProgramado(int cents, int day) => _send('PUT', '/programado', {'valor_centavos': cents, 'dia': day});
  Future<void> deleteProgramado() => _send('DELETE', '/programado');

  /// Divisão do fundo entre as metas (por ordem ou por porcentagem).
  Future<void> saveSplit(Map<String, Object> cfg) => _send('PUT', '/config/divisao', cfg);

  /// Cartela da viagem: casas em centavos.
  Future<void> addCard(List<int> cells, {int? goalId, bool weekly = false}) =>
      _send('POST', '/cartelas', {'valores': cells, 'meta_id': goalId, if (weekly) 'tipo': 'semanas'});
  Future<void> deleteCard(int id) => _send('DELETE', '/cartelas/$id');

  /// Risca a casa. Com [movementId], usa um aporte já registrado; sem ele, registra hoje um aporte do valor da casa.
  /// Devolve o id do aporte.
  Future<int?> markCell(int cardId, int cell, {int? movementId}) async =>
      ((await _send('POST', '/cartelas/$cardId/casas/$cell', {'movimento_id': ?movementId})) as Map?)?['movimento_id'] as int?;
  Future<void> unmarkCell(int cardId, int cell) => _send('DELETE', '/cartelas/$cardId/casas/$cell');

  Future<void> editMovement(int id, {required MoveType type, required String date, int cents = 0, String? note}) =>
      _send('PUT', '/movimentos/$id', {'tipo': type.name, 'data': date, 'valor_centavos': cents, 'obs': note});

  /// Apaga e devolve o número para desfazer (o servidor guarda o registro por 1 dia).
  Future<int?> deleteMovement(int id) async => ((await _send('DELETE', '/movimentos/$id')) as Map?)?['desfazer'] as int?;

  /// Traz de volta o que foi apagado (aporte, saque ou compra), igual ao que era.
  Future<void> undo(int id) => _send('POST', '/desfazer/$id');

  /// Cria ou edita a meta; devolve o id dela.
  Future<int?> saveGoal({
    int? id,
    required String name,
    required String icon,
    required int targetCents,
    required String? deadline, // null: sem prazo
    required bool couple,
    String currency = 'BRL',
    Map<String, dynamic>? budget,
    String? tripDate,
    bool? inflationAdjusted, // null: o servidor mantém como está
    String? inflationSince, // AAAA-MM dos preços do valor (null: o servidor decide)
    bool? secret, // meta pessoal surpresa (null: o servidor mantém)
    String? occasion, // data do casal que gerou a meta (só ao criar)
  }) async =>
      ((await _send(id == null ? 'POST' : 'PUT', id == null ? '/metas' : '/metas/$id', {
        'nome': name,
        'icone': icon,
        'alvo_centavos': targetCents,
        'prazo': deadline ?? noDeadline,
        'dono': couple ? 'casal' : 'eu',
        'moeda': currency,
        'orcamento': budget,
        'ida': tripDate,
        'corrigir_ipca': ?inflationAdjusted,
        'ipca_desde': ?inflationSince,
        'secreta': ?secret,
        'ocasiao': ?occasion,
      })) as Map?)?['id'] as int?;

  /// Pausa a meta até o mês [until] (AAAA-MM, quando ela volta), com a parte do fundo dela hoje ([cents]);
  /// [postpone] meses empurram o prazo junto. [until] null: retoma agora.
  Future<void> pauseGoal(int id, {String? until, int cents = 0, int postpone = 0}) => _send('PUT', '/metas/$id/pausa', {
    'ate': until,
    if (until != null) 'centavos': cents,
    if (until != null && postpone > 0) 'adiar_meses': postpone,
  });

  /// Compra da viagem (nova ou editada). [body] já no formato do servidor.
  Future<void> savePurchase(int? id, Map<String, dynamic> body) => _send(id == null ? 'POST' : 'PUT', id == null ? '/compras' : '/compras/$id', body);
  Future<int?> deletePurchase(int id) async => ((await _send('DELETE', '/compras/$id')) as Map?)?['desfazer'] as int?;

  /// Foto de capa da meta: baixar (null se não tiver), trocar (devolve a versão) e tirar.
  Future<Uint8List?> goalPhoto(int goalId) async {
    try {
      return (await _raw('GET', '/metas/$goalId/foto')).bodyBytes;
    } on ApiError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<String?> saveGoalPhoto(int goalId, Uint8List bytes, String type) async {
    final r = await _raw('PUT', '/metas/$goalId/foto', body: bytes, type: type);
    return (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['versao'] as String?;
  }

  Future<void> deleteGoalPhoto(int goalId) => _send('DELETE', '/metas/$goalId/foto');

  /// Desafios do mês do casal. Concluir com [save] cria o aporte com o que economizaram.
  Future<void> addChallenge(String title, {String? month, int? estimateCents}) => _send('POST', '/desafios', {
        'titulo': title,
        'mes': ?month,
        'estimativa_centavos': ?estimateCents,
      });
  Future<void> updateChallenge(int id, {String? status, int? savedCents, bool save = false, String? date}) => _send('PUT', '/desafios/$id', {
        'status': ?status,
        'economia_centavos': ?savedCents,
        if (save) 'aportar': true,
        'data': ?date,
      });
  Future<void> deleteChallenge(int id) => _send('DELETE', '/desafios/$id');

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

  /// Cor da pessoa logada (chave de personColors).
  Future<void> setColor(String key) => _send('PUT', '/me', {'cor': key});

  /// Aniversário da pessoa logada (MM-DD), ou null para apagar.
  Future<void> setBirthday(String? mmdd) => _send('PUT', '/me', {'aniversario': mmdd});

  /// Apelido carinhoso para a outra pessoa (vazio ou null apaga).
  Future<void> setNickname(int personId, String? nickname) => _send('PUT', '/pessoas/$personId/apelido', {'apelido': nickname});

  /// Começo do namoro (AAAA-MM-DD), ou null para apagar.
  Future<void> setDatingStart(String? date) => _send('PUT', '/config/namoro', {'data': date});

  Future<void> addWish(String title, {int? priceCents, String? link}) =>
      _send('POST', '/desejos', {'titulo': title, 'preco_centavos': priceCents, 'link': link});
  Future<void> editWish(int id, {required String title, int? priceCents, String? link}) =>
      _send('PUT', '/desejos/$id', {'titulo': title, 'preco_centavos': priceCents, 'link': link});
  /// Preço conferido (o mesmo ou um novo): o desejo volta a ter preço de hoje.
  Future<void> checkWishPrice(int id, int cents) => _send('PUT', '/desejos/$id', {'preco_centavos': cents, 'preco_conferido': true});
  Future<void> linkWish(int id, int? goalId) => _send('PUT', '/desejos/$id', {'meta_id': goalId});
  Future<void> deleteWish(int id) => _send('DELETE', '/desejos/$id');
  Future<void> likeWish(int id, bool like) => _send(like ? 'POST' : 'DELETE', '/desejos/$id/curtir');

  /// Carinho num aporte da outra pessoa ([emoji] null: tira).
  Future<void> react(int movementId, String? emoji) =>
      emoji == null ? _send('DELETE', '/movimentos/$movementId/reacao') : _send('PUT', '/movimentos/$movementId/reacao', {'emoji': emoji});

  /// Link dos avisos do celular (aportes da outra pessoa e carinhos, sem valores). Devolve o link inteiro.
  Future<String> createNotifyLink() async => '$apiBase${((await _send('POST', '/avisos', {})) as Map)['caminho']}';
  Future<void> deleteNotifyLink() => _send('DELETE', '/avisos');

  /// Agenda (Google Agenda e outras): se o link está ligado e quando a agenda buscou as datas pela última vez.
  Future<Map<String, dynamic>> agendaStatus() async => ((await _send('GET', '/agenda')) as Map).cast<String, dynamic>();

  /// Cria o link da agenda, ou troca por um novo (o antigo para de funcionar na hora). Devolve o link inteiro.
  Future<String> createAgenda() async => '$apiBase${((await _send('POST', '/agenda', {})) as Map)['caminho']}';

  /// Desliga a agenda: o link para de funcionar.
  Future<void> deleteAgenda() => _send('DELETE', '/agenda');
}
