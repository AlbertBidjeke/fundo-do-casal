// Moedas da viagem: nomes, bandeiras, formatação e cotações vindas do servidor.

import 'package:intl/intl.dart';

class CurrencyInfo {
  final String code, name, country, countryCode;
  /// Moedas de valor baixo (peso chileno etc.) aparecem como "R$ 1 = 180 CLP".
  final bool small;
  const CurrencyInfo(this.code, this.name, this.country, this.countryCode, {this.small = false});

  /// Bandeira em emoji a partir do código do país (CL -> 🇨🇱).
  String get flag => flagOf(countryCode);
  int get decimals => small ? 0 : 2;
}

const currencies = <CurrencyInfo>[
  CurrencyInfo('USD', 'Dólar americano', 'Estados Unidos', 'US'),
  CurrencyInfo('EUR', 'Euro', 'Europa', 'EU'),
  CurrencyInfo('ARS', 'Peso argentino', 'Argentina', 'AR', small: true),
  CurrencyInfo('CLP', 'Peso chileno', 'Chile', 'CL', small: true),
  CurrencyInfo('UYU', 'Peso uruguaio', 'Uruguai', 'UY'),
  CurrencyInfo('PYG', 'Guarani', 'Paraguai', 'PY', small: true),
  CurrencyInfo('BOB', 'Boliviano', 'Bolívia', 'BO'),
  CurrencyInfo('PEN', 'Sol peruano', 'Peru', 'PE'),
  CurrencyInfo('COP', 'Peso colombiano', 'Colômbia', 'CO', small: true),
];

const brl = CurrencyInfo('BRL', 'Real', 'Brasil', 'BR');

CurrencyInfo? currencyOf(String code) => code == 'BRL' ? brl : currencies.where((c) => c.code == code).firstOrNull;

/// Países que podem aparecer na meta (bandeira no lugar do ícone).
CurrencyInfo? countryOf(String countryCode) =>
    countryCode == 'BR' ? brl : currencies.where((c) => c.countryCode == countryCode).firstOrNull;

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
  const Quote(this.code, this.value, this.change, this.avg90, this.avg365, this.min365, this.max365, this.days, this.history, this.quotedAt);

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
