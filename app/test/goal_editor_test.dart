import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/currency.dart';

void main() {
  final chile = countryOf('CL')!, argentina = countryOf('AR')!, eua = countryOf('US')!, europa = countryOf('EU')!;

  test('o nome da meta acompanha a bandeira escolhida', () {
    expect(goalNameForCountry('', chile), 'Viagem Chile');
    expect(goalNameForCountry('Viagem Chile', argentina), 'Viagem Argentina');
    // trocar de novo, sem precisar apagar o nome
    expect(goalNameForCountry(goalNameForCountry('Viagem Chile', argentina), eua), 'Viagem Estados Unidos');
    expect(goalNameForCountry('Viagem Chile 2027', argentina), 'Viagem Argentina 2027');
  });

  test('preposições acompanham o país', () {
    expect(goalNameForCountry('Viagem ao Chile', argentina), 'Viagem à Argentina');
    expect(goalNameForCountry('Lua de mel no Chile', eua), 'Lua de mel nos Estados Unidos');
    expect(goalNameForCountry('Mochilão pela Europa', chile), 'Mochilão pelo Chile');
    expect(goalNameForCountry('Férias para a Argentina', chile), 'Férias para o Chile');
    expect(goalNameForCountry('No Chile com amor', europa), 'Na Europa com amor');
  });

  test('nomes sem país ficam como estão', () {
    expect(goalNameForCountry('Lua de mel', chile), 'Lua de mel');
    expect(goalNameForCountry('Viagem Chile', chile), 'Viagem Chile');
    expect(goalNameForCountry('Chile e Argentina', argentina), 'Chile e Argentina');
    // "Peru" dentro de outra palavra não é o país
    expect(goalNameForCountry('Fim de semana em Peruíbe', chile), 'Fim de semana em Peruíbe');
  });

  test('trocar a moeda converte os valores digitados pela cotação', () {
    const clp = 0.0055, usd = 5.6; // reais por 1 unidade
    // comida de CLP 25.000 por dia vira dólar com centavos
    final (exactUsd, shownUsd) = convertAmount(25000, clp, usd, 'USD');
    expect(shownUsd, 24.55);
    // voltar para o peso chileno devolve o número digitado, sem perder nada no caminho
    expect(convertAmount(exactUsd, usd, clp, 'CLP').$2, 25000);
    // em peso chileno não há centavos
    expect(convertAmount(10, usd, clp, 'CLP').$2, 10182);
    // valor da meta: arredonda para cima, e a volta não sobe 1 real por arredondamento
    final (exactClp, shownClp) = convertAmount(15000, 1, clp, 'CLP', ceil: true);
    expect(shownClp, 2727273);
    expect(convertAmount(exactClp, clp, 1, 'BRL', ceil: true).$2, 15000);
  });
}
