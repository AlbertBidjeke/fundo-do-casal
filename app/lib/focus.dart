// Selic esperada pelo mercado (Boletim Focus, do Banco Central) e o calendário do Copom.
// O celular busca o Focus direto no Banco Central (que recusa a Cloudflare) e guarda a última resposta; nada vai
// para o servidor. Sem internet, vale a última que deu certo.

import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Reuniões do Copom: [1º dia, 2º dia (decisão), código da reunião no Focus]. Mesmo calendário do app de notícias
/// (2026: comunicado do BC; 2027: Comunicado nº 45.452). Atualizar quando sair o calendário de 2028.
const copomMeetings = <(String, String, String)>[
  ('2026-12-08', '2026-12-09', 'R8/2026'),
  ('2027-01-26', '2027-01-27', 'R1/2027'),
  ('2027-03-16', '2027-03-17', 'R2/2027'),
  ('2027-04-27', '2027-04-28', 'R3/2027'),
  ('2027-06-15', '2027-06-16', 'R4/2027'),
  ('2027-08-03', '2027-08-04', 'R5/2027'),
  ('2027-09-21', '2027-09-22', 'R6/2027'),
  ('2027-10-26', '2027-10-27', 'R7/2027'),
  ('2027-12-07', '2027-12-08', 'R8/2027'),
];

/// Selic esperada (mediana, % ao ano) em cada reunião do Copom, na pesquisa Focus do dia [date].
class FocusSelic {
  final String date; // AAAA-MM-DD da pesquisa
  final Map<String, double> byMeeting; // 'R1/2027' -> 13.75
  const FocusSelic(this.date, this.byMeeting);

  Map<String, Object> toJson() => {'data': date, 'reunioes': byMeeting};
  static FocusSelic? fromJson(Object? j) {
    if (j is! Map) return null;
    final m = j['reunioes'];
    if (j['data'] is! String || m is! Map) return null;
    return FocusSelic(j['data'] as String, {for (final e in m.entries) '${e.key}': (e.value as num).toDouble()});
  }

  /// A resposta do Banco Central: fica só a pesquisa mais recente.
  static FocusSelic? fromOlinda(Map<String, dynamic> j) {
    final rows = (j['value'] as List? ?? const []).whereType<Map>().toList();
    if (rows.isEmpty) return null;
    final last = rows.map((r) => '${r['Data']}').reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    final by = <String, double>{
      for (final r in rows)
        if ('${r['Data']}' == last && r['Mediana'] is num && r['Reuniao'] is String) r['Reuniao'] as String: (r['Mediana'] as num).toDouble(),
    };
    return by.isEmpty ? null : FocusSelic(last, by);
  }

  /// Dia da decisão de uma reunião: do calendário; as que ainda não têm data (anos seguintes) usam o mesmo mês do
  /// ano anterior, só para a conta da média.
  static String? decisionDay(String code) {
    for (final (_, d2, c) in copomMeetings) {
      if (c == code) return d2;
    }
    final m = RegExp(r'^R(\d)/(\d{4})$').firstMatch(code);
    if (m == null) return null;
    final prev = decisionDay('R${m[1]}/${int.parse(m[2]!) - 1}');
    return prev == null ? null : '${int.parse(prev.substring(0, 4)) + 1}${prev.substring(4)}';
  }

  /// Selic esperada (% ao ano) valendo no mês [ym]: a da última reunião decidida antes do dia 1º dele.
  double? selicIn(String ym) {
    final dated = [
      for (final e in byMeeting.entries)
        if (decisionDay(e.key) case final day?) (day, e.value),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (dated.isEmpty) return null;
    final before = dated.where((x) => x.$1.compareTo('$ym-01') < 0).lastOrNull;
    return (before ?? dated.first).$2;
  }

  /// Rendimento mensal equivalente aos próximos [months] meses a partir de [ym], com a Selic que o mercado espera.
  double? monthlyRate(String ym, {int months = 24}) {
    var y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7));
    var growth = 1.0;
    for (var k = 0; k < months; k++) {
      final a = selicIn('$y-${m.toString().padLeft(2, '0')}');
      if (a == null) return null;
      growth *= math.pow(1 + a / 100, 1 / 12);
      if (++m == 13) {
        m = 1;
        y++;
      }
    }
    return math.pow(growth, 1 / months) - 1;
  }

  /// A Selic média (% ao ano) que o mercado espera nos próximos [months] meses.
  double? averageSelic(String ym, {int months = 24}) {
    final r = monthlyRate(ym, months: months);
    return r == null ? null : (math.pow(1 + r, 12) - 1) * 100;
  }
}

/// Reunião do Copom da semana: do 6º dia antes da decisão até o dia dela. null fora disso.
({String start, String decision, String code})? copomThisWeek(String today) {
  for (final (d1, d2, code) in copomMeetings) {
    final days = DateTime.parse(d2).difference(DateTime.parse(today)).inDays;
    if (days >= 0 && days <= 6) return (start: d1, decision: d2, code: code);
  }
  return null;
}

/// Código da reunião anterior a [code] no calendário (ou null).
String? previousMeeting(String code) {
  final i = copomMeetings.indexWhere((x) => x.$3 == code);
  return i > 0 ? copomMeetings[i - 1].$3 : null;
}

const _key = 'focus_selic', _atKey = 'focus_selic_em';
const _url = 'https://olinda.bcb.gov.br/olinda/servico/Expectativas/versao/v1/odata/ExpectativasMercadoSelic'
    '?\$top=60&\$filter=baseCalculo%20eq%200&\$orderby=Data%20desc&\$format=json&\$select=Data,Reuniao,Mediana';

/// O Focus guardado no celular (ou null se nunca buscou).
Future<FocusSelic?> loadFocus() async {
  final raw = (await SharedPreferences.getInstance()).getString(_key);
  if (raw == null) return null;
  try {
    return FocusSelic.fromJson(jsonDecode(raw));
  } catch (_) {
    return null;
  }
}

/// Busca o Focus no Banco Central, no máximo a cada 12 horas. Se falhar, fica o guardado.
Future<FocusSelic?> refreshFocus({http.Client? client}) async {
  final prefs = await SharedPreferences.getInstance();
  final saved = await loadFocus();
  final at = DateTime.tryParse(prefs.getString(_atKey) ?? '');
  if (saved != null && at != null && DateTime.now().difference(at).inHours < 12) return saved;
  try {
    final c = client ?? http.Client();
    final r = await c.get(Uri.parse(_url)).timeout(const Duration(seconds: 15));
    if (client == null) c.close();
    if (r.statusCode != 200) return saved;
    final f = FocusSelic.fromOlinda(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>);
    if (f == null) return saved;
    await prefs.setString(_key, jsonEncode(f.toJson()));
    await prefs.setString(_atKey, DateTime.now().toIso8601String());
    return f;
  } catch (_) {
    return saved;
  }
}

/// Quanto uma Selic [cut] pontos menor tira de uma meta até o prazo: com [base] reais nela hoje, [monthly] reais por
/// mês e [months] meses, rendendo [monthlyRate] ao mês. Devolve o valor a menos no prazo e em quantos dias de aporte
/// isso equivale (o atraso para juntar o mesmo valor).
({double less, double days}) selicCutEffect({
  required double base,
  required double monthly,
  required int months,
  required double monthlyRate,
  double cut = 0.5,
}) {
  double fv(double r) {
    if (months <= 0) return base;
    final g = math.pow(1 + r, months).toDouble();
    return base * g + (r.abs() < 1e-12 ? monthly * months : monthly * (g - 1) / r);
  }

  final annual = math.pow(1 + monthlyRate, 12) - 1;
  final lower = math.pow(math.max(0.0, 1 + annual - cut / 100), 1 / 12) - 1;
  final less = math.max(0.0, fv(monthlyRate) - fv(lower.toDouble()));
  return (less: less, days: monthly <= 0 ? 0 : less / (monthly * 12 / 365));
}
