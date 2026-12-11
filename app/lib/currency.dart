// Moedas da viagem: nomes, bandeiras, formatação e cotações vindas do servidor.

import 'package:intl/intl.dart';

class CurrencyInfo {
  final String code, name, country, countryCode;
  /// Moedas de valor baixo (peso chileno etc.) aparecem como "R$ 1 = 180 CLP".
  final bool small;
  /// País conhecido por inflação alta. Vale mesmo antes de o servidor ter 1 ano de cotações.
  final bool highInflation;
  const CurrencyInfo(this.code, this.name, this.country, this.countryCode, {this.small = false, this.highInflation = false});

  /// Bandeira em emoji a partir do código do país (CL -> 🇨🇱).
  String get flag => flagOf(countryCode);
  /// Nome curto do país, para caber ao lado da bandeira.
  String get shortCountry => countryCode == 'US' ? 'EUA' : country;
  int get decimals => small ? 0 : 2;
}

const currencies = <CurrencyInfo>[
  CurrencyInfo('USD', 'Dólar americano', 'Estados Unidos', 'US'),
  CurrencyInfo('EUR', 'Euro', 'Europa', 'EU'),
  CurrencyInfo('ARS', 'Peso argentino', 'Argentina', 'AR', small: true, highInflation: true),
  CurrencyInfo('CLP', 'Peso chileno', 'Chile', 'CL', small: true),
  CurrencyInfo('UYU', 'Peso uruguaio', 'Uruguai', 'UY'),
  CurrencyInfo('PYG', 'Guarani', 'Paraguai', 'PY', small: true),
  CurrencyInfo('BOB', 'Boliviano', 'Bolívia', 'BO', highInflation: true),
  CurrencyInfo('PEN', 'Sol peruano', 'Peru', 'PE'),
  CurrencyInfo('COP', 'Peso colombiano', 'Colômbia', 'CO', small: true),
];

const brl = CurrencyInfo('BRL', 'Real', 'Brasil', 'BR');

/// Quanto cada moeda ganhou/perdeu contra o dólar em 1 ano (vem do servidor; -0,4 = perdeu 40%).
final Map<String, double> yearChangeVsUsd = {};

/// Perdeu mais que isso contra o dólar em 1 ano: trata como moeda de inflação alta.
const unstableDrop = -0.15;

/// Moeda que perde valor rápido: preços sobem tanto que é melhor planejar a viagem em dólar.
bool isUnstable(String code) {
  if (code == 'BRL' || code == 'USD') return false;
  return (currencyOf(code)?.highInflation ?? false) || (yearChangeVsUsd[code] ?? 0) <= unstableDrop;
}

/// Moeda em que o app planeja os custos de uma viagem a um país com esta moeda.
String planCurrencyOf(String code) => isUnstable(code) ? 'USD' : code;

/// Explica por que a moeda é instável ("perdeu 43% contra o dólar em 12 meses" ou "inflação alta").
String unstableReason(String code) {
  final c = yearChangeVsUsd[code];
  final name = currencyOf(code)?.name.toLowerCase() ?? code;
  if (c != null && c <= unstableDrop) return 'O $name perdeu ${(-c * 100).round()}% do valor contra o dólar em 12 meses';
  return 'O $name perde valor rápido (inflação alta no país)';
}

CurrencyInfo? currencyOf(String code) => code == 'BRL' ? brl : currencies.where((c) => c.code == code).firstOrNull;

/// Países que podem aparecer na meta (bandeira no lugar do ícone).
CurrencyInfo? countryOf(String countryCode) =>
    countryCode == 'BR' ? brl : currencies.where((c) => c.countryCode == countryCode).firstOrNull;

/// Artigo de cada país ("o Chile", "a Argentina", "os Estados Unidos"); o que não está aqui é "o".
const _articles = {'US': 'os', 'EU': 'a', 'AR': 'a', 'BO': 'a', 'CO': 'a'};

/// Preposição + artigo, pelo artigo do país: ao/à/aos, no/na/nos, do/da/dos, pelo/pela/pelos, o/a/os.
const _withArticle = {
  'a': {'o': 'ao', 'a': 'à', 'os': 'aos'},
  'em': {'o': 'no', 'a': 'na', 'os': 'nos'},
  'de': {'o': 'do', 'a': 'da', 'os': 'dos'},
  'por': {'o': 'pelo', 'a': 'pela', 'os': 'pelos'},
  '': {'o': 'o', 'a': 'a', 'os': 'os'},
};
const _prepOf = {
  'ao': 'a', 'à': 'a', 'aos': 'a', 'no': 'em', 'na': 'em', 'nos': 'em', 'do': 'de', 'da': 'de', 'dos': 'de',
  'pelo': 'por', 'pela': 'por', 'pelos': 'por', 'o': '', 'a': '', 'os': '',
};

/// País com preposição e artigo: [prep] 'em' -> "no Chile", "na Argentina"; 'de' -> "do Chile", "dos Estados Unidos".
String countryWith(String prep, String countryCode) {
  final c = countryOf(countryCode);
  if (c == null) return '';
  return '${_withArticle[prep]![_articles[countryCode] ?? 'o']!} ${c.country}';
}

/// "no Chile", "na Argentina", "nos Estados Unidos", "na Europa".
String inCountry(String countryCode) => countryWith('em', countryCode);

RegExp _countryIn(String country) => RegExp(
  '(?<!\\p{L})(?:(${_prepOf.keys.join('|')})\\s+)?${RegExp.escape(country)}(?!\\p{L})',
  caseSensitive: false,
  unicode: true,
);

/// Nome da meta depois de escolher a bandeira de [to]. Vazio vira "Viagem Chile"; um nome que cita
/// outro país da lista passa a citar [to] ("Viagem ao Chile" -> "Viagem à Argentina"). Um nome sem
/// país ("Lua de mel") ou que já cita [to] ("Chile e Argentina") fica como está.
String goalNameForCountry(String name, CurrencyInfo to) {
  if (name.trim().isEmpty) return 'Viagem ${to.country}';
  if (_countryIn(to.country).hasMatch(name)) return name;
  for (final from in [brl, ...currencies]) {
    final m = _countryIn(from.country).firstMatch(name);
    if (m == null) continue;
    final prep = m.group(1);
    var lead = '';
    if (prep != null) {
      lead = _withArticle[_prepOf[prep.toLowerCase()]]![_articles[to.countryCode] ?? 'o']!;
      if (prep[0] != prep[0].toLowerCase()) lead = lead[0].toUpperCase() + lead.substring(1);
      lead += ' ';
    }
    return name.replaceRange(m.start, m.end, '$lead${to.country}');
  }
  return name;
}

/// Converte um valor digitado para a moeda [to] pelas cotações em reais (reais por 1 unidade de cada moeda).
/// Devolve o valor exato, para converter de novo sem somar arredondamentos, e o valor para mostrar no campo:
/// sem centavos nas moedas de valor baixo; [ceil] arredonda para cima (valor da meta).
(double, double) convertAmount(double v, double rateFrom, double rateTo, String to, {bool ceil = false}) {
  final exact = v * rateFrom / rateTo;
  final cents = (exact * 100).round() / 100;
  final shown = ceil ? cents.ceilToDouble() : (currencyOf(to)?.small ?? false) ? exact.roundToDouble() : cents;
  return (exact, shown);
}

/// Notas de dinheiro em circulação mais comuns (atalhos do conversor e dicas do país).
const banknotes = <String, List<int>>{
  'USD': [1, 5, 10, 20, 50, 100],
  'EUR': [5, 10, 20, 50, 100, 200],
  'ARS': [1000, 2000, 10000, 20000],
  'CLP': [1000, 2000, 5000, 10000, 20000],
  'UYU': [20, 50, 100, 200, 500, 1000, 2000],
  'PYG': [2000, 5000, 10000, 20000, 50000, 100000],
  'BOB': [10, 20, 50, 100, 200],
  'PEN': [10, 20, 50, 100, 200],
  'COP': [2000, 5000, 10000, 20000, 50000, 100000],
};

/// Número digitado à mão: "15.000" e "15000" são quinze mil; "15,50" e "1.5" têm centavos.
double? parseTyped(String s) {
  var t = s.replaceAll(RegExp(r'[^0-9,.]'), '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', '');
  }
  return double.tryParse(t);
}

/// Número no padrão brasileiro, sem símbolo: 15.000 / 97,40.
String numberBr(double v, int decimals) => NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: decimals).format(v);

String flagOf(String countryCode) =>
    String.fromCharCodes(countryCode.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 0x41));

/// Valor numa moeda: "CLP 2.000.000", "US$ 1.500,00", "R$ 100,00".
String inCurrency(double v, String code) {
  final c = currencyOf(code) ?? brl;
  final symbol = switch (code) { 'BRL' => 'R\$', 'USD' => 'US\$', 'EUR' => '€', _ => code };
  return NumberFormat.currency(locale: 'pt_BR', symbol: symbol, decimalDigits: c.decimals).format(v);
}

/// Número com casas decimais adequadas ao tamanho (0,0055 / 5,69).
String rateText(double v) {
  final digits = v >= 1 ? 2 : v >= 0.1 ? 3 : v >= 0.01 ? 4 : 5;
  return NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: digits).format(v);
}

class Quote {
  final String code;
  final double value; // reais por 1 unidade
  final double change; // % no dia
  final double? avg90, avg365, min365, max365;
  final int days;
  final List<(String, double)> history;
  final String? quotedAt;
  final double? yearVsUsd; // ganho/perda contra o dólar em 1 ano
  const Quote(this.code, this.value, this.change, this.avg90, this.avg365, this.min365, this.max365, this.days, this.history, this.quotedAt,
      [this.yearVsUsd]);

  CurrencyInfo get info => currencyOf(code)!;

  /// Quanto a cotação está abaixo (negativo) ou acima da média de 1 ano.
  double? get vsAvg => avg365 == null || avg365 == 0 ? null : value / avg365! - 1;
  bool get belowAverage => (vsAvg ?? 0) < 0;

  factory Quote.fromJson(Map<String, dynamic> j) {
    double? n(Object? v) => (v as num?)?.toDouble();
    return Quote(
      j['codigo'] as String,
      n(j['valor'])!,
      n(j['variacao']) ?? 0,
      n(j['media90']),
      n(j['media365']),
      n(j['min365']),
      n(j['max365']),
      (j['dias'] as num?)?.toInt() ?? 0,
      [for (final e in (j['historico'] as List? ?? const [])) (e[0] as String, (e[1] as num).toDouble())],
      j['cotado_em'] as String?,
      n(j['queda_ano']),
    );
  }
}

class Quotes {
  final DateTime updatedAt;
  final List<Quote> list;
  const Quotes(this.updatedAt, this.list);
  factory Quotes.fromJson(Map<String, dynamic> j) => Quotes(
        DateTime.tryParse(j['atualizado_em'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        [for (final q in j['moedas'] as List) Quote.fromJson(q as Map<String, dynamic>)],
      );
}
