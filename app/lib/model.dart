// Dados que vêm do servidor.

import 'dart:convert';

import 'budget.dart';

enum MoveType { aporte, saque, pulo }

class Person {
  final int id;
  /// [realName]: o nome que a própria pessoa escolheu; o app mostra o [nickname] dado pela outra pessoa, se houver.
  final String email, realName;
  final String? photo;
  final int reminderDay;
  final bool reminderOn;
  final List<int> quickCents;
  /// Cor escolhida (verde, rosa, azul...); null: a de sempre.
  final String? color;
  /// Apelido carinhoso que a outra pessoa deu (aparece no lugar do nome).
  final String? nickname;
  /// Aniversário (MM-DD), opcional.
  final String? birthday;
  const Person(this.id, this.email, this.realName, this.photo, this.reminderDay, this.reminderOn, this.quickCents,
      {this.color, this.nickname, this.birthday});

  /// O nome que aparece no app: o apelido, ou o nome.
  String get name => nickname ?? realName;

  factory Person.fromJson(Map<String, dynamic> j) => Person(
        j['id'] as int,
        j['email'] as String,
        j['nome'] as String,
        j['foto'] as String?,
        (j['dia_lembrete'] as num?)?.toInt() ?? 5,
        j['lembrete_ativo'] != false,
        ((j['valores_rapidos'] as List?) ?? const [10000, 15000, 20000]).map((e) => (e as num).toInt()).toList(),
        color: j['cor'] as String?,
        nickname: (j['apelido'] as String?)?.trim().isEmpty ?? true ? null : (j['apelido'] as String).trim(),
        birthday: j['aniversario'] as String?,
      );
}

class Movement {
  final int id, personId;
  final String asset, date, status, origin;
  final MoveType type;
  final int cents;
  final String? note;
  const Movement({
    required this.id,
    required this.personId,
    required this.date,
    required this.type,
    required this.cents,
    this.asset = 'TESOURO_RESERVA',
    this.status = 'estimado',
    this.origin = 'manual',
    this.note,
  });

  double get amount => cents / 100;
  bool get confirmed => status == 'confirmado';

  /// Aporte programado que o app registrou sozinho e ainda espera a pessoa conferir no banco.
  bool get pending => origin == 'programado';

  factory Movement.fromJson(Map<String, dynamic> j) => Movement(
        id: j['id'] as int,
        personId: j['pessoa_id'] as int,
        asset: j['ativo'] as String? ?? 'TESOURO_RESERVA',
        date: j['data'] as String,
        type: MoveType.values.byName(j['tipo'] as String),
        cents: (j['valor_centavos'] as num).toInt(),
        status: j['status'] as String? ?? 'estimado',
        origin: j['origem'] as String? ?? 'manual',
        note: j['obs'] as String?,
      );
}

/// Prazo que o servidor guarda para uma meta sem prazo (o banco exige um prazo; este fica depois de todos).
const noDeadline = '9999-12';

/// Pausa de uma meta: dos meses [since] até antes de [until] (o mês em que ela volta). Durante a pausa a meta fica com a
/// parte do fundo que tinha ao pausar ([cents]), não recebe dinheiro novo e sai do combinado e do ritmo.
class GoalPause {
  final String since, until; // AAAA-MM
  final int cents;
  const GoalPause(this.since, this.until, this.cents);

  bool covers(String month) => since.compareTo(month) <= 0 && month.compareTo(until) < 0;

  static GoalPause? parse(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return GoalPause(j['desde'] as String, j['ate'] as String, (j['centavos'] as num).toInt());
    } catch (_) {
      return null;
    }
  }
}

class Goal {
  final int id;
  final String owner; // 'casal' ou o id da pessoa
  final String name, icon, createdAt;
  /// Mês do prazo (AAAA-MM); null: meta sem prazo ("um dia").
  final String? deadline;
  final int targetCents;
  final bool inflationAdjusted;
  /// Moeda do valor da meta (BRL, USD, CLP...).
  final String currency;
  /// Orçamento da viagem que gerou o valor da meta (opcional).
  final TripBudget? budget;
  /// Data da ida da viagem (AAAA-MM-DD), opcional.
  final String? tripDate;
  /// Plano de compra de moeda aos poucos (opcional).
  final CurrencyPlan? currencyPlan;
  /// Quem criou a meta (null nas metas antigas).
  final int? createdBy;
  /// Meta em reais corrigida pelo IPCA ([inflationAdjusted]): mês (AAAA-MM) dos preços do valor guardado.
  final String? inflationSince;
  /// Pausa (a última que foi marcada), ou null.
  final GoalPause? pause;
  /// Meta pessoal surpresa: a outra pessoa só sabe que existe (o servidor nem manda a meta para ela).
  final bool secret;
  /// Data do casal que gerou a meta: 'aniv:ID:ANO' ou 'namoro:ANO' (ex.: 'aniv:2:2027').
  final String? occasion;
  /// Dia (AAAA-MM-DD) em que a surpresa foi revelada (na mão ou no dia da ocasião), para a comemoração dos dois.
  final String? revealedAt;
  const Goal(this.id, this.owner, this.name, this.icon, this.targetCents, this.deadline, this.inflationAdjusted, this.createdAt,
      [this.currency = 'BRL', this.budget, this.tripDate, this.currencyPlan, this.createdBy, this.inflationSince, this.pause, this.secret = false,
      this.occasion, this.revealedAt]);

  /// Pausada no mês [month] (AAAA-MM).
  bool pausedIn(String month) => pause?.covers(month) ?? false;

  /// Valor da meta na moeda dela.
  double get target => targetCents / 100;
  /// Bandeira escolhida (icone = 'pais:CL'), ou null.
  String? get country => icon.startsWith('pais:') ? icon.substring(5) : null;
  bool get isCouple => owner == 'casal';
  int? get personId => isCouple ? null : int.tryParse(owner);
  String get createdOn => createdAt.length >= 10 ? createdAt.substring(0, 10) : createdAt;

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
        j['id'] as int,
        '${j['dono']}',
        j['nome'] as String,
        j['icone'] as String? ?? 'savings',
        (j['alvo_centavos'] as num).toInt(),
        j['prazo'] == noDeadline ? null : j['prazo'] as String,
        j['corrigir_ipca'] == true,
        j['criado_em'] as String? ?? '',
        j['moeda'] as String? ?? 'BRL',
        TripBudget.parse(j['orcamento']),
        j['ida'] as String?,
        CurrencyPlan.parse(j['plano_moeda']),
        (j['criado_por'] as num?)?.toInt(),
        j['ipca_desde'] as String?,
        GoalPause.parse(j['pausa']),
        j['secreta'] == true,
        j['ocasiao'] as String?,
        j['revelada_em'] as String?,
      );
}

/// Plano de compra de moeda: comprar [total] de [currency] aos poucos, de [from] a [to] (AAAA-MM), com lembrete no [day].
class CurrencyPlan {
  final String currency;
  final double total;
  final String from, to;
  final int day;
  const CurrencyPlan(this.currency, this.total, this.from, this.to, this.day);

  Map<String, dynamic> toJson() => {'moeda': currency, 'total': total, 'de': from, 'ate': to, 'dia': day};

  static CurrencyPlan? parse(Object? raw) {
    if (raw == null) return null;
    try {
      final Object? j = raw is String ? (raw.isEmpty ? null : jsonDecode(raw)) : raw;
      if (j is! Map) return null;
      return CurrencyPlan('${j['moeda']}', (j['total'] as num).toDouble(), '${j['de']}', '${j['ate']}', (j['dia'] as num?)?.toInt() ?? 10);
    } catch (_) {
      return null;
    }
  }
}

/// Tarefa do checklist da viagem.
class ChecklistItem {
  final int id, goalId;
  final String item;
  final String? deadline; // AAAA-MM-DD
  final String? doneAt; // quando foi marcada (UTC)
  final int? doneBy, createdBy;
  const ChecklistItem(this.id, this.goalId, this.item, this.deadline, this.doneAt, this.doneBy, this.createdBy);

  bool get done => doneAt != null;

  factory ChecklistItem.fromJson(Map<String, dynamic> j) => ChecklistItem(
        j['id'] as int,
        j['meta_id'] as int,
        j['item'] as String,
        j['prazo'] as String?,
        j['feito_em'] as String?,
        (j['feito_por'] as num?)?.toInt(),
        (j['criado_por'] as num?)?.toInt(),
      );
}

/// Investimento fora do Tesouro Reserva, de uma pessoa.
/// kind: selic (Tesouro Selic), cdi (% do CDI: CDB, LCI, LCA), pre (taxa fixa ao ano), moeda (moeda guardada), manual (valor informado).
class Investment {
  final int id, personId;
  final String name, kind;
  final double? rate; // % do CDI ou % ao ano
  final bool taxFree;
  final String? currency, maturity;
  final int? goalId;
  final String createdAt;
  const Investment(this.id, this.personId, this.name, this.kind, this.rate, this.taxFree, this.currency, this.maturity, this.goalId, this.createdAt);

  /// Rende por uma taxa (Selic, CDI ou fixa): o app calcula o valor sozinho.
  bool get computed => kind == 'selic' || kind == 'cdi' || kind == 'pre';

  factory Investment.fromJson(Map<String, dynamic> j) => Investment(
        j['id'] as int,
        j['pessoa_id'] as int,
        j['nome'] as String,
        j['tipo'] as String,
        (j['taxa'] as num?)?.toDouble(),
        j['isento'] == true || j['isento'] == 1,
        j['moeda'] as String?,
        j['vencimento'] as String?,
        (j['meta_id'] as num?)?.toInt(),
        j['criado_em'] as String? ?? '',
      );
}

/// Aplicação, resgate ou (tipo manual) valor atualizado de um investimento.
class InvMove {
  final int id, investmentId;
  final String date, type; // aplicacao | resgate | valor
  final int cents;
  final double? quantity; // unidades da moeda (tipo moeda)
  const InvMove(this.id, this.investmentId, this.date, this.type, this.cents, [this.quantity]);

  double get amount => cents / 100;

  factory InvMove.fromJson(Map<String, dynamic> j) => InvMove(
        j['id'] as int,
        j['investimento_id'] as int,
        j['data'] as String,
        j['tipo'] as String,
        (j['valor_centavos'] as num).toInt(),
        (j['quantidade'] as num?)?.toDouble(),
      );
}

/// Compra já feita para uma meta de viagem.
class Purchase {
  final int id, goalId;
  final String item; // passagens | hospedagem | seguro | passeios | moeda | outro
  final String description, date, currency;
  final double value; // na moeda [currency]
  final int brlCents; // quanto saiu em reais
  final bool fromFund; // saiu do fundo do casal (senão: cartão/outra conta)
  final int? paidBy;
  final int installments;
  final String? firstInstallment; // AAAA-MM
  final String? cancelUntil; // AAAA-MM-DD
  final int? createdBy;
  const Purchase({
    required this.id,
    required this.goalId,
    required this.item,
    required this.description,
    required this.date,
    required this.currency,
    required this.value,
    required this.brlCents,
    required this.fromFund,
    this.paidBy,
    this.installments = 1,
    this.firstInstallment,
    this.cancelUntil,
    this.createdBy,
  });

  double get brl => brlCents / 100;

  factory Purchase.fromJson(Map<String, dynamic> j) => Purchase(
        id: j['id'] as int,
        goalId: j['meta_id'] as int,
        item: j['item'] as String,
        description: j['descricao'] as String,
        date: j['data'] as String,
        currency: j['moeda'] as String? ?? 'BRL',
        value: (j['valor'] as num).toDouble(),
        brlCents: (j['valor_brl_centavos'] as num).toInt(),
        fromFund: j['origem'] == 'fundo',
        paidBy: (j['pago_por'] as num?)?.toInt(),
        installments: (j['parcelas'] as num?)?.toInt() ?? 1,
        firstInstallment: j['primeira_parcela'] as String?,
        cancelUntil: j['cancelar_ate'] as String?,
        createdBy: (j['criado_por'] as num?)?.toInt(),
      );
}

/// Desafio do mês do casal ("um mês sem delivery"). status: ativo | feito | nao_deu.
class Challenge {
  final int id;
  final String month, title, status;
  final int? estimateCents, savedCents, aporteId, createdBy;
  final String? doneAt;
  const Challenge(this.id, this.month, this.title, this.status, this.estimateCents, this.savedCents, this.aporteId, this.createdBy, this.doneAt);

  bool get active => status == 'ativo';
  bool get done => status == 'feito';

  factory Challenge.fromJson(Map<String, dynamic> j) => Challenge(
        j['id'] as int,
        j['mes'] as String,
        j['titulo'] as String,
        j['status'] as String? ?? 'ativo',
        (j['estimativa_centavos'] as num?)?.toInt(),
        (j['economia_centavos'] as num?)?.toInt(),
        (j['aporte_id'] as num?)?.toInt(),
        (j['criado_por'] as num?)?.toInt(),
        j['concluido_em'] as String?,
      );
}

/// Aporte programado no banco: no dia, o servidor registra sozinho, "a confirmar".
class Programado {
  final int personId, cents, day;
  final String since; // AAAA-MM-DD
  final String? lastMonth; // AAAA-MM do último mês já registrado
  const Programado(this.personId, this.cents, this.day, this.since, this.lastMonth);

  factory Programado.fromJson(Map<String, dynamic> j) => Programado(
        (j['pessoa_id'] as num).toInt(),
        (j['valor_centavos'] as num).toInt(),
        (j['dia'] as num).toInt(),
        j['desde'] as String? ?? '',
        j['ultimo_mes'] as String?,
      );
}

/// Casa riscada da cartela: o aporte que a riscou, quem e quando.
class CardMark {
  final int movementId, personId;
  final String at;
  const CardMark(this.movementId, this.personId, this.at);
}

/// Cartela da viagem: casas com valores que somam um extra. Cada aporte extra risca uma casa do mesmo valor.
class SavingsCard {
  final int id;
  final int? goalId, createdBy;
  final List<int> cells; // valor de cada casa, em centavos
  final Map<int, CardMark> marks; // posição da casa -> risco
  final String createdAt;
  /// 'cartela' (a cartela da viagem) ou 'semanas' (desafio das 52 semanas: a casa k é a semana k + 1).
  final String kind;
  const SavingsCard(this.id, this.goalId, this.createdBy, this.cells, this.marks, this.createdAt, {this.kind = 'cartela'});

  bool get weekly => kind == 'semanas';
  int get totalCents => cells.fold(0, (a, b) => a + b);
  int get markedCents => marks.keys.where((k) => k < cells.length).fold(0, (a, k) => a + cells[k]);
  bool get complete => cells.isNotEmpty && marks.keys.where((k) => k < cells.length).length >= cells.length;

  factory SavingsCard.fromJson(Map<String, dynamic> j) => SavingsCard(
        j['id'] as int,
        (j['meta_id'] as num?)?.toInt(),
        (j['criado_por'] as num?)?.toInt(),
        [for (final v in (j['valores'] as List? ?? const [])) (v as num).toInt()],
        {
          for (final c in (j['casas'] as List? ?? const []))
            ((c as Map)['casa'] as num).toInt(): CardMark((c['movimento_id'] as num).toInt(), (c['pessoa_id'] as num).toInt(), '${c['marcado_em'] ?? ''}'),
        },
        j['criado_em'] as String? ?? '',
        kind: j['tipo'] as String? ?? 'cartela',
      );
}

/// Desejo da lista do casal. Quem anota já curte; com as duas curtidas pode virar meta.
class Wish {
  final int id, createdBy;
  final String title, createdAt;
  final int? priceCents, goalId;
  final String? link;
  final List<int> likes; // quem curtiu
  /// Dia (AAAA-MM-DD) em que o preço foi anotado ou conferido (null: desejo antigo, vale o dia em que foi anotado).
  final String? pricedAt;
  const Wish(this.id, this.title, this.priceCents, this.link, this.goalId, this.createdBy, this.likes, [this.createdAt = '', this.pricedAt]);

  /// Dia do preço: o conferido por último ou, sem ele, o dia em que o desejo foi anotado.
  String? get priceDate => priceCents == null ? null : pricedAt ?? (createdAt.length >= 10 ? createdAt.substring(0, 10) : null);

  bool likedBy(int personId) => likes.contains(personId);

  factory Wish.fromJson(Map<String, dynamic> j) => Wish(
        j['id'] as int,
        j['titulo'] as String,
        (j['preco_centavos'] as num?)?.toInt(),
        j['link'] as String?,
        (j['meta_id'] as num?)?.toInt(),
        (j['criado_por'] as num).toInt(),
        [for (final p in (j['curtidas'] as List? ?? const [])) (p as num).toInt()],
        j['criado_em'] as String? ?? '',
        j['preco_em'] as String?,
      );
}

/// Carinho (emoji) que uma pessoa mandou num aporte da outra.
class Reaction {
  final int movementId, personId;
  final String emoji, at;
  const Reaction(this.movementId, this.personId, this.emoji, [this.at = '']);

  factory Reaction.fromJson(Map<String, dynamic> j) =>
      Reaction((j['movimento_id'] as num).toInt(), (j['pessoa_id'] as num).toInt(), j['emoji'] as String, j['criado_em'] as String? ?? '');
}

class SelicDay {
  final String date;
  final double rate; // % ao dia
  const SelicDay(this.date, this.rate);
}

class AppData {
  final Person me;
  final List<Person> people;
  final List<Movement> movements;
  final List<Goal> goals;
  final List<SelicDay> selic;
  final Map<String, String> config;
  final String today;
  /// Cotação atual em reais (USD -> 5,69).
  final Map<String, double> rates;
  final List<Purchase> purchases;
  final Map<String, double> yearVsUsd; // ganho/perda de cada moeda contra o dólar em 1 ano
  final List<ChecklistItem> checklist;
  final List<Investment> investments;
  final List<InvMove> invMoves;
  /// IPCA do IBGE: variação % de cada mês (AAAA-MM -> 0,33), desde 2026.
  final Map<String, double> ipca;
  /// Metas com foto de capa: id da meta -> versão (quando a foto mudou).
  final Map<int, String> photos;
  final List<Challenge> challenges;
  /// Quando o servidor buscou as cotações de [rates].
  final DateTime? ratesAt;
  /// Aportes programados no banco (um por pessoa, no máximo).
  final List<Programado> programados;
  /// Cartelas da viagem (a mais nova é a que aparece).
  final List<SavingsCard> cards;
  /// Lista de desejos do casal.
  final List<Wish> wishes;
  /// Carinhos nos aportes.
  final List<Reaction> reactions;
  /// Metas secretas da outra pessoa: só o id e de quem é (nome, valor e prazo ficam no servidor).
  final List<(int, int)> secretGoals;
  const AppData(this.me, this.people, this.movements, this.goals, this.selic, this.config, this.today,
      [this.rates = const {},
      this.purchases = const [],
      this.yearVsUsd = const {},
      this.checklist = const [],
      this.investments = const [],
      this.invMoves = const [],
      this.ipca = const {},
      this.photos = const {},
      this.challenges = const [],
      this.ratesAt,
      this.programados = const [],
      this.cards = const [],
      this.wishes = const [],
      this.reactions = const [],
      this.secretGoals = const []]);

  /// A outra pessoa do casal (null enquanto ela ainda não entrou no app).
  Person? get partner => people.where((p) => p.id != me.id).firstOrNull;
  Person person(int id) => people.firstWhere((p) => p.id == id, orElse: () => me);

  /// O aporte programado de uma pessoa (null se ela não usa).
  Programado? programadoOf(int personId) => programados.where((p) => p.personId == personId).firstOrNull;

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
        Person.fromJson(j['eu'] as Map<String, dynamic>),
        (j['pessoas'] as List).map((e) => Person.fromJson(e as Map<String, dynamic>)).toList(),
        (j['movimentos'] as List).map((e) => Movement.fromJson(e as Map<String, dynamic>)).toList(),
        (j['metas'] as List).map((e) => Goal.fromJson(e as Map<String, dynamic>)).toList(),
        (j['selic'] as List).map((e) => SelicDay(e[0] as String, (e[1] as num).toDouble())).toList(),
        (j['config'] as Map).map((k, v) => MapEntry('$k', '$v')),
        j['hoje'] as String,
        ((j['cotacoes'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', (v as num).toDouble())),
        [for (final c in (j['compras'] as List? ?? const [])) Purchase.fromJson(c as Map<String, dynamic>)],
        ((j['quedas_ano'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', (v as num).toDouble())),
        [for (final c in (j['checklist'] as List? ?? const [])) ChecklistItem.fromJson(c as Map<String, dynamic>)],
        [for (final c in (j['investimentos'] as List? ?? const [])) Investment.fromJson(c as Map<String, dynamic>)],
        [for (final c in (j['inv_movimentos'] as List? ?? const [])) InvMove.fromJson(c as Map<String, dynamic>)],
        {for (final e in (j['ipca'] as List? ?? const [])) '${(e as List)[0]}': (e[1] as num).toDouble()},
        {for (final e in ((j['fotos'] as Map?) ?? const {}).entries) int.parse('${e.key}'): '${e.value}'},
        [for (final c in (j['desafios'] as List? ?? const [])) Challenge.fromJson(c as Map<String, dynamic>)],
        j['cotacoes_em'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['cotacoes_em'] as num).toInt()),
        [for (final c in (j['programados'] as List? ?? const [])) Programado.fromJson(c as Map<String, dynamic>)],
        [for (final c in (j['cartelas'] as List? ?? const [])) SavingsCard.fromJson(c as Map<String, dynamic>)],
        [for (final c in (j['desejos'] as List? ?? const [])) Wish.fromJson(c as Map<String, dynamic>)],
        [for (final c in (j['reacoes'] as List? ?? const [])) Reaction.fromJson(c as Map<String, dynamic>)],
        [
          for (final c in (j['metas_secretas'] as List? ?? const []))
            if (int.tryParse('${(c as Map)['dono']}') case final owner?) ((c['id'] as num).toInt(), owner),
        ],
      );
}
