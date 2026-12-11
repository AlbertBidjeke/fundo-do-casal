import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/budget.dart';
import 'package:fundo_casal/country_tips.dart';
import 'package:fundo_casal/currency.dart';
import 'package:fundo_casal/destination.dart';
import 'package:fundo_casal/importers.dart';
import 'package:fundo_casal/model.dart';

Goal goal(int id, {String icon = 'savings', String currency = 'BRL', String deadline = '2027-07', String? trip, TripBudget? budget}) =>
    Goal(id, 'casal', 'Meta $id', icon, 100000, deadline, false, '2026-01-01', currency, budget, trip);

AppData data(List<Goal> goals, {String today = '2026-12-10'}) =>
    AppData(const Person(1, 'a', 'Ana', null, 5, true, [10000]), const [], const [], goals, const [], const {}, today);

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  test('número digitado: milhar com ponto, centavos com vírgula', () {
    expect(parseTyped('15.000'), 15000);
    expect(parseTyped('1.000.000'), 1000000);
    expect(parseTyped('15000'), 15000);
    expect(parseTyped('15,50'), 15.5);
    expect(parseTyped('1.234,56'), 1234.56);
    expect(parseTyped('1.5'), 1.5);
    expect(parseTyped('R\$ 97,40'), 97.4);
    expect(parseTyped(''), isNull);
  });

  test('país com preposição e artigo', () {
    expect(inCountry('CL'), 'no Chile');
    expect(inCountry('AR'), 'na Argentina');
    expect(inCountry('US'), 'nos Estados Unidos');
    expect(countryWith('de', 'EU'), 'da Europa');
    expect(countryWith('de', 'PE'), 'do Peru');
  });

  test('destino: país e moeda local, mesmo com a meta em dólar', () {
    final ar = goal(1, icon: 'pais:AR', currency: 'USD');
    expect(tripCountry(ar), 'AR');
    expect(localCurrency(ar), 'ARS');
    expect(tripCountry(goal(2, currency: 'USD')), 'US');
    expect(tripCountry(goal(3, icon: 'pais:BR')), isNull);
    expect(localCurrency(goal(4)), isNull);
  });

  test('próxima viagem: a mais perto que ainda não acabou', () {
    final chile = goal(1, icon: 'pais:CL', currency: 'CLP', trip: '2027-03-01');
    final peru = goal(2, icon: 'pais:PE', currency: 'PEN', trip: '2027-08-01');
    final passada = goal(3, icon: 'pais:UY', currency: 'UYU', trip: '2026-11-01', budget: const TripBudget(nights: 5));
    final casa = goal(4, deadline: '2027-01');
    expect(nextTrip(data([peru, chile, passada, casa]))?.id, 1);
    // durante a viagem (ida + noites) ela ainda conta
    expect(nextTrip(data([passada], today: '2026-11-04'))?.id, 3);
    expect(nextTrip(data([casa])), isNull);
  });

  test('extrato compartilhado: descobre se é da Wise, da B3 ou do banco', () {
    expect(guessStatement(bytes('OFXHEADER:100\n<OFX></OFX>'), 'extrato.ofx'), 'banco');
    expect(guessStatement(bytes('Data;Descrição;Valor\n01/12/2026;TESOURO RESERVA;-100,00\n'), 'extrato.csv'), 'banco');
    expect(
      guessStatement(bytes('TransferWise ID,Date,Amount,Currency,Description,Exchange From,Exchange To,Exchange Rate\n'), 'wise.csv'),
      'wise',
    );
    expect(
      guessStatement(bytes('Entrada/Saída;Data;Movimentação;Produto;Instituição;Quantidade\nCredito;01/12/2026;Compra;Tesouro Reserva;X;1\n'), 'b3.csv'),
      'b3',
    );
  });

  test('cartão da viagem com as cores da bandeira: texto branco legível', () {
    for (final country in flagColors.keys) {
      final cores = flagGradient(country)!;
      expect(cores.length, inInclusiveRange(2, 3), reason: country);
      for (final c in cores) {
        final contraste = 1.05 / (c.computeLuminance() + 0.05);
        expect(contraste, greaterThanOrEqualTo(4.5), reason: '$country ${c.toARGB32().toRadixString(16)}');
      }
    }
  });

  test('dicas e cores existem para todos os destinos do app', () {
    for (final c in currencies) {
      expect(countryTips.containsKey(c.countryCode), isTrue, reason: c.countryCode);
      expect(flagColors.containsKey(c.countryCode), isTrue, reason: c.countryCode);
      expect(banknotes.containsKey(c.code), isTrue, reason: c.code);
    }
  });
}
