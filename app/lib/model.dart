// Dados que vêm do servidor.

enum MoveType { aporte, saque, pulo }

class Person {
  final int id;
  final String email, name;
  final String? photo;
  final int reminderDay;
  final bool reminderOn;
  final List<int> quickCents;
  const Person(this.id, this.email, this.name, this.photo, this.reminderDay, this.reminderOn, this.quickCents);

  factory Person.fromJson(Map<String, dynamic> j) => Person(
        j['id'] as int,
        j['email'] as String,
        j['nome'] as String,
        j['foto'] as String?,
        (j['dia_lembrete'] as num?)?.toInt() ?? 5,
        j['lembrete_ativo'] != false,
        ((j['valores_rapidos'] as List?) ?? const [10000, 15000, 20000]).map((e) => (e as num).toInt()).toList(),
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

class Goal {
  final int id;
  final String owner; // 'casal' ou o id da pessoa
  final String name, icon, deadline, createdAt;
  final int targetCents;
  final bool inflationAdjusted;
  /// Moeda do valor da meta (BRL, USD, CLP...).
  final String currency;
  const Goal(this.id, this.owner, this.name, this.icon, this.targetCents, this.deadline, this.inflationAdjusted, this.createdAt, [this.currency = 'BRL']);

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
        j['prazo'] as String,
        j['corrigir_ipca'] == true,
        j['criado_em'] as String? ?? '',
        j['moeda'] as String? ?? 'BRL',
      );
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
  const AppData(this.me, this.people, this.movements, this.goals, this.selic, this.config, this.today, [this.rates = const {}]);

  /// A outra pessoa do casal (null enquanto ela ainda não entrou no app).
  Person? get partner => people.where((p) => p.id != me.id).firstOrNull;
  Person person(int id) => people.firstWhere((p) => p.id == id, orElse: () => me);

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
        Person.fromJson(j['eu'] as Map<String, dynamic>),
        (j['pessoas'] as List).map((e) => Person.fromJson(e as Map<String, dynamic>)).toList(),
        (j['movimentos'] as List).map((e) => Movement.fromJson(e as Map<String, dynamic>)).toList(),
        (j['metas'] as List).map((e) => Goal.fromJson(e as Map<String, dynamic>)).toList(),
        (j['selic'] as List).map((e) => SelicDay(e[0] as String, (e[1] as num).toDouble())).toList(),
        (j['config'] as Map).map((k, v) => MapEntry('$k', '$v')),
        j['hoje'] as String,
        ((j['cotacoes'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', (v as num).toDouble())),
      );
}
