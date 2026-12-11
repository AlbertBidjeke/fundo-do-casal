// Dicas de cada destino, guardadas no próprio app (funcionam sem internet).
// Regras de entrada mudam: o app sempre lembra de conferir no site do Itamaraty antes de viajar.

class CountryTips {
  final String tipping, plugs, money, emergency, documents;
  /// (frase no idioma do país, o que quer dizer)
  final List<(String, String)> phrases;
  final List<String> goodToKnow;
  const CountryTips({
    required this.tipping,
    required this.plugs,
    required this.money,
    required this.phrases,
    required this.emergency,
    required this.documents,
    this.goodToKnow = const [],
  });
}

const _rgMercosul = 'Brasileiro entra com o RG (emitido há menos de 10 anos e em bom estado) ou com o passaporte válido. A CNH não vale.';

const countryTips = <String, CountryTips>{
  'CL': CountryTips(
    tipping: 'A conta do restaurante vem com a "propina sugerida" de 10%. Não é obrigatória: o garçom pergunta se pode incluir ("¿Incluyo la propina?").',
    plugs: 'Tipos C e L, 220 V. O plugue brasileiro de 2 pinos finos costuma entrar no tipo C; o de 3 pinos, não. Leve um adaptador universal. '
        'Aparelho bivolt funciona direto; o que é só 127 V precisa de transformador.',
    money: 'Peso chileno (CLP). Notas de 1.000, 2.000, 5.000, 10.000 e 20.000; moedas de 10, 50, 100 e 500. '
        'Os preços aparecem com "\$", mas são pesos, não dólares.',
    phrases: [
      ('¿Cuánto cuesta?', 'Quanto custa?'),
      ('La cuenta, por favor.', 'A conta, por favor.'),
      ('¿Aceptan tarjeta?', 'Aceitam cartão?'),
      ('Al tiro', 'Na hora, já (gíria chilena)'),
      ('¿Cachai?', 'Entendeu? (gíria chilena)'),
      ('Bacán', 'Legal, massa'),
      ('Una luca', 'Mil pesos'),
    ],
    emergency: '131 ambulância · 132 bombeiros · 133 polícia (Carabineros).',
    documents: _rgMercosul,
    goodToKnow: [
      'Hotel: estrangeiro que paga em dólar (em espécie ou com cartão de fora) pode ficar livre do IVA de 19% na hospedagem. '
          'Pergunte no check-in e guarde o comprovante de entrada que a imigração (PDI) entrega.',
      'Horário: no verão chileno (de setembro a abril) é o mesmo de Brasília; no inverno, 1 hora a menos.',
      'Em Santiago, a água da torneira é potável.',
    ],
  ),
  'AR': CountryTips(
    tipping: 'É costume deixar uns 10% no restaurante; não vem na conta, e muitos lugares só aceitam a gorjeta em dinheiro. '
        'O "cubierto" (pão e serviço de mesa) é cobrado à parte e não é gorjeta.',
    plugs: 'Tipo I (pinos chatos em V), 220 V. O plugue brasileiro não entra: leve adaptador. Aparelho bivolt funciona direto.',
    money: 'Peso argentino (ARS). Com a inflação, as notas mais usadas são as de 1.000, 2.000, 10.000 e 20.000. Os preços também usam "\$".',
    phrases: [
      ('¿Cuánto sale?', 'Quanto custa?'),
      ('¿Me cobrás?', 'Pode fechar a conta?'),
      ('Che', 'Ei, cara'),
      ('Copado', 'Legal'),
      ('Una luca', 'Mil pesos'),
      ('Quilombo', 'Bagunça, confusão'),
    ],
    emergency: '911 polícia (em Buenos Aires e em muitas cidades) · 107 ambulância (SAME) · 100 bombeiros.',
    documents: _rgMercosul,
    goodToKnow: [
      'Horário: o mesmo de Brasília.',
      'Em Buenos Aires, a água da torneira é potável.',
    ],
  ),
  'UY': CountryTips(
    tipping: 'Uns 10% no restaurante quando o serviço foi bom; normalmente não vem na conta.',
    plugs: 'Tomadas de vários tipos (C, F, I e L), 220 V. O plugue brasileiro de 2 pinos finos costuma entrar no C e no F; leve um adaptador universal.',
    money: 'Peso uruguaio (UYU). Notas de 20, 50, 100, 200, 500, 1.000 e 2.000; moedas de 1, 2, 5, 10 e 50. Em muitos lugares turísticos também aceitam dólar.',
    phrases: [
      ('¿Cuánto sale?', 'Quanto custa?'),
      ('¿Me traés la cuenta?', 'Me traz a conta?'),
      ('Ta', 'Tá bom, ok'),
      ('Bo', 'Ei, você'),
      ('Bárbaro', 'Ótimo'),
    ],
    emergency: '911 para tudo (polícia, ambulância e bombeiros).',
    documents: _rgMercosul,
    goodToKnow: [
      'Pagando com cartão estrangeiro em restaurante, o turista costuma ter parte do IVA devolvida no ato. A regra é renovada de tempos em tempos: confira na conta.',
      'Horário: o mesmo de Brasília.',
    ],
  ),
  'PY': CountryTips(
    tipping: 'Uns 10% no restaurante, quando não vem incluído.',
    plugs: 'Tipo C, 220 V. O plugue brasileiro de 2 pinos finos costuma entrar; o de 3 pinos precisa de adaptador.',
    money: 'Guarani (PYG): os números são grandes. Notas de 2.000, 5.000, 10.000, 20.000, 50.000 e 100.000. Perto da fronteira, muita loja aceita real e dólar.',
    phrases: [
      ('¿Cuánto cuesta?', 'Quanto custa?'),
      ("Mba'éichapa?", 'Tudo bem? (guarani)'),
      ('Iporã', 'Bom, tudo certo (guarani)'),
      ('Aguyje', 'Obrigado (guarani)'),
      ('Jaha', 'Vamos (guarani)'),
    ],
    emergency: '911 polícia · 141 ambulância · 132 bombeiros.',
    documents: _rgMercosul,
    goodToKnow: [
      'Compras: antes de comprar muito, confira a cota de isenção da Receita Federal para a volta (por terra é diferente de avião).',
      'Horário: o mesmo de Brasília.',
    ],
  ),
  'BO': CountryTips(
    tipping: 'Uns 5% a 10% no restaurante, quando o serviço não vem incluído.',
    plugs: 'Tipos A e C, 230 V na maior parte do país. Em La Paz, alguns lugares têm 115 V: confira antes de ligar um aparelho que não é bivolt.',
    money: 'Boliviano (BOB). Notas de 10, 20, 50, 100 e 200; moedas de 10, 20 e 50 centavos e de 1, 2 e 5 bolivianos.',
    phrases: [
      ('¿Cuánto es?', 'Quanto é?'),
      ('La cuenta, por favor.', 'A conta, por favor.'),
      ('¿Tiene cambio?', 'Tem troco?'),
      ('¿Me da la yapa?', 'Me dá um extra? (o "chorinho" da feira)'),
    ],
    emergency: '110 polícia · 118 ambulância · 119 bombeiros.',
    documents: '$_rgMercosul Leve o Certificado Internacional de Vacinação contra a febre amarela: pode ser pedido na entrada.',
    goodToKnow: [
      'Altitude: La Paz fica a uns 3.600 m. Vá com calma no primeiro dia e beba bastante água; o chá de coca ajuda com o "soroche" (mal da altitude).',
      'Horário: 1 hora a menos que Brasília.',
      'Beba só água engarrafada.',
    ],
  ),
  'PE': CountryTips(
    tipping: 'Uns 10% no restaurante. Em alguns, o "servicio" já vem na conta: confira antes.',
    plugs: 'Tipos A e C, 220 V. O plugue brasileiro de 2 pinos finos costuma entrar no tipo C; leve adaptador para o de 3 pinos.',
    money: 'Sol (PEN). Notas de 10, 20, 50, 100 e 200; moedas de 10, 20 e 50 céntimos e de 1, 2 e 5 soles. Confira o troco: nota rasgada costuma ser recusada.',
    phrases: [
      ('¿Cuánto cuesta?', 'Quanto custa?'),
      ('¿Me hace un descuentito?', 'Faz um descontinho?'),
      ('Al toque', 'Na hora, rapidinho'),
      ('Chévere', 'Legal'),
      ('Pata', 'Amigo'),
    ],
    emergency: '105 polícia · 116 bombeiros · 106 ambulância (SAMU).',
    documents: _rgMercosul,
    goodToKnow: [
      'Hotel: estrangeiro que fica até 60 dias no país não paga o IGV de 18% na hospedagem, mostrando o documento e o registro de entrada.',
      'Altitude: Cusco fica a uns 3.400 m. Chegue com calma e beba bastante água; o chá de coca ajuda.',
      'Horário: 2 horas a menos que Brasília.',
      'Beba só água engarrafada.',
    ],
  ),
  'CO': CountryTips(
    tipping: 'O restaurante pergunta se pode incluir a "propina voluntaria" de 10%. É opcional: pode recusar.',
    plugs: 'Tipos A e B, 110 V. O plugue brasileiro não entra: leve adaptador. Aparelho bivolt funciona; o que é só 220 V precisa de transformador.',
    money: 'Peso colombiano (COP): os números são grandes. Notas de 2.000, 5.000, 10.000, 20.000, 50.000 e 100.000. Os preços usam "\$".',
    phrases: [
      ('¿Cuánto vale?', 'Quanto custa?'),
      ('¿Qué más?', 'E aí, tudo bem?'),
      ('Un tinto, por favor.', 'Um café preto (tinto é café, não vinho!)'),
      ('A la orden', 'Às ordens (você vai ouvir muito)'),
      ('Parce', 'Amigo'),
      ('Bacano', 'Legal'),
    ],
    emergency: '123 para tudo (polícia, ambulância e bombeiros).',
    documents: '$_rgMercosul A vacina contra a febre amarela é recomendada e pode ser exigida em alguns parques nacionais.',
    goodToKnow: [
      'Horário: 2 horas a menos que Brasília.',
      'Em Bogotá e Medellín, a água da torneira é potável; no resto, prefira a engarrafada.',
    ],
  ),
  'US': CountryTips(
    tipping: 'Esperada: de 18% a 20% no restaurante (não vem na conta; para grupos às vezes já vem a "gratuity", confira). '
        'Bar: 1 a 2 dólares por bebida. Táxi e Uber: 15% a 20%.',
    plugs: 'Tipos A e B, 120 V. O plugue brasileiro não entra: leve adaptador. Aparelho bivolt funciona; o que é só 220 V precisa de transformador.',
    money: 'Dólar (USD). Notas de 1, 5, 10, 20, 50 e 100, parecidas entre si: confira o valor antes de pagar. Moedas de 1, 5, 10 e 25 centavos. '
        'O preço da etiqueta não inclui o imposto (sales tax), que é somado no caixa e muda de estado para estado.',
    phrases: [
      ('How much is it?', 'Quanto custa?'),
      ('Can I get the check, please?', 'A conta, por favor.'),
      ('Can I pay by card?', 'Posso pagar com cartão?'),
      ('Where is the restroom?', 'Onde fica o banheiro?'),
      ('Just looking, thanks.', 'Só estou olhando, obrigado.'),
    ],
    emergency: '911 para tudo.',
    documents: 'Passaporte válido e visto americano.',
    goodToKnow: [
      'Horário: depende do estado. Nova York e Miami: 2 horas a menos que Brasília (1 hora no horário de verão americano, de março a novembro).',
    ],
  ),
  'EU': CountryTips(
    tipping: 'Opcional na maior parte da Europa: o serviço costuma vir incluído. Arredondar a conta ou deixar de 5% a 10% quando o atendimento foi bom é gentil.',
    plugs: 'Na maioria dos países do euro, tipos C e F (na França e na Bélgica, E), 230 V. O plugue brasileiro de 2 pinos finos costuma entrar; o de 3 pinos, não. '
        'Irlanda, Malta e Chipre usam o tipo G (o britânico): precisa de adaptador.',
    money: 'Euro (EUR). Notas de 5, 10, 20, 50, 100 e 200; moedas de 1, 2, 5, 10, 20 e 50 centavos e de 1 e 2 euros.',
    phrases: [
      ('Bonjour / Buongiorno / Guten Tag / Buenos días', 'Bom dia (francês, italiano, alemão, espanhol)'),
      ('Merci / Grazie / Danke / Gracias', 'Obrigado'),
      ("L'addition / Il conto / Die Rechnung / La cuenta", 'A conta'),
      ('Do you speak English?', 'Você fala inglês? (funciona em quase todo lugar turístico)'),
    ],
    emergency: '112 em toda a União Europeia.',
    documents: 'Passaporte válido. Brasileiro não precisa de visto para turismo (até 90 dias a cada 180). '
        'Confira antes se a autorização ETIAS já está sendo exigida e leve seguro-viagem (pode ser pedido na imigração).',
    goodToKnow: [
      'Horário: Portugal, 3 horas a mais que Brasília (4 no verão europeu). França, Itália, Espanha e Alemanha: 4 a mais (5 no verão europeu).',
    ],
  ),
};
