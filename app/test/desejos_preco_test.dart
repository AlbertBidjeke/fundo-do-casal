// Ideias 139 (as duas Selic na linha do tempo), 140 (preço do desejo conferido) e 141 (quanto o preço mudou).
import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/screens/couple_goals_cards.dart';
import 'package:fundo_casal/screens/goal_timeline.dart';

Goal _goal(int id, String owner) => Goal(id, owner, 'Colar', 'redeem', 50000, '2027-03', false, '2027-01-01');

void main() {
  test('preço do desejo: pede conferência depois de 60 dias', () {
    Wish w({int? price = 90000, String created = '2026-10-01 10:00:00', String? pricedAt}) =>
        Wish(1, 'Bicicleta', price, null, null, 2, const [2], created, pricedAt);
    expect(stalePriceAge(w(), '2026-11-30'), isNull); // 60 dias
    expect(stalePriceAge(w(), '2026-12-01'), 61);
    expect(stalePriceAge(w(pricedAt: '2026-11-20'), '2026-12-01'), isNull, reason: 'conferido há pouco');
    expect(stalePriceAge(w(price: null), '2027-12-01'), isNull, reason: 'sem preço não há o que conferir');
    expect([ageText(61), ageText(95), ageText(400), ageText(800)], ['2 meses', '3 meses', '1 ano', '2 anos']);
  });

  test('quanto o preço mudou desde o de antes', () {
    expect(priceChangeText(1120_00, 1000_00, '2026-08-10'), 'subiu 12% desde ago/2026');
    expect(priceChangeText(900_00, 1000_00, '2026-08-10'), 'caiu 10% desde ago/2026');
    expect(priceChangeText(1002_00, 1000_00, '2026-08-10'), isNull, reason: 'arredonda para 0%');
    expect(priceChangeText(1000_00, null, null), isNull, reason: 'sem histórico');
    expect(priceChangeText(null, 1000_00, '2026-08-10'), isNull, reason: 'sem preço');
    final w = Wish.fromJson({'id': 1, 'titulo': 'Fone', 'preco_centavos': 1120_00, 'criado_por': 2, 'preco_anterior_centavos': 1000_00, 'preco_anterior_em': '2026-08-10'});
    expect(priceChangeText(w.priceCents, w.prevPriceCents, w.prevPricedAt), 'subiu 12% desde ago/2026');
  });

  test('linha do tempo: a outra Selic só aparece quando muda o mês', () {
    final g = _goal(1, 'casal');
    expect(TimelineStop(g, 5, false, hasOther: true, other: 6).otherDiffers, isTrue);
    expect(TimelineStop(g, 5, false, hasOther: true, other: 5).otherDiffers, isFalse);
    expect(TimelineStop(g, 5, false, other: 7).otherDiffers, isFalse, reason: 'sem o Focus no celular');
    expect(TimelineStop(g, 0, true, hasOther: true, other: 3).otherDiffers, isFalse, reason: 'já chegou');
  });
}
