// Orçamento da viagem: a meta sai da soma de hospedagem, comida, passeios e passagens.

import 'dart:convert';

class TripBudget {
  final int nights, people;
  /// Na moeda da meta: hospedagem por noite (o quarto), comida e passeios por pessoa por dia.
  final double lodging, food, tours;
  /// Passagens e seguro, em reais (o total do casal).
  final double flightsBrl;
  /// Folga para imprevistos, em %.
  final double margin;
  const TripBudget({
    this.nights = 7,
    this.people = 2,
    this.lodging = 0,
    this.food = 0,
    this.tours = 0,
    this.flightsBrl = 0,
    this.margin = 10,
  });

  int get days => nights + 1;

  /// Cópia trocando só o que for informado.
  TripBudget copyWith({int? nights, int? people, double? lodging, double? food, double? tours, double? flightsBrl, double? margin}) => TripBudget(
        nights: nights ?? this.nights,
        people: people ?? this.people,
        lodging: lodging ?? this.lodging,
        food: food ?? this.food,
        tours: tours ?? this.tours,
        flightsBrl: flightsBrl ?? this.flightsBrl,
        margin: margin ?? this.margin,
      );
  double get lodgingTotal => nights * lodging;
  double get foodTotal => days * people * food;
  double get toursTotal => days * people * tours;

  /// Passagens convertidas para a moeda da meta ([rate] = reais por 1 unidade).
  double flightsIn(double rate) => rate <= 0 ? 0 : flightsBrl / rate;
  double subtotal(double rate) => lodgingTotal + foodTotal + toursTotal + flightsIn(rate);
  double marginTotal(double rate) => subtotal(rate) * margin / 100;
  double total(double rate) => subtotal(rate) + marginTotal(rate);

  Map<String, dynamic> toJson() => {
        'noites': nights,
        'pessoas': people,
        'hospedagem': lodging,
        'comida': food,
        'passeios': tours,
        'passagens_brl': flightsBrl,
        'margem': margin,
      };

  static TripBudget? parse(Object? raw) {
    if (raw == null) return null;
    final Object? j = raw is String ? (raw.isEmpty ? null : jsonDecode(raw)) : raw;
    if (j is! Map) return null;
    double n(String k) => (j[k] as num?)?.toDouble() ?? 0;
    return TripBudget(
      nights: n('noites').round(),
      people: n('pessoas').round().clamp(1, 20),
      lodging: n('hospedagem'),
      food: n('comida'),
      tours: n('passeios'),
      flightsBrl: n('passagens_brl'),
      margin: n('margem'),
    );
  }
}
