import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/year_review.dart';

AppData dataOn(String today, List<String> movementDates) {
  const me = Person(1, 'ele@teste', 'ele', null, 5, true, []);
  return AppData(me, const [me], [
    for (var i = 0; i < movementDates.length; i++) Movement(id: i + 1, personId: 1, date: movementDates[i], type: MoveType.aporte, cents: 10000),
  ], const [], const [], const {}, today);
}

void main() {
  test('a retrospectiva de cada ano só aparece a partir de 15 de dezembro', () {
    expect(revealedReviewYear('2026-12-09'), 2025);
    expect(revealedReviewYear('2026-12-14'), 2025);
    expect(revealedReviewYear('2026-12-15'), 2026);
    expect(revealedReviewYear('2026-12-31'), 2026);
    expect(revealedReviewYear('2027-01-10'), 2026);
    expect(revealedReviewYear('2027-11-30'), 2026);
  });

  test('anos disponíveis: do primeiro registro até o último ano liberado', () {
    // primeiro ano de uso: escondida até 15/12
    expect(reviewYears(dataOn('2026-12-09', ['2026-05-04'])), isEmpty);
    expect(reviewYears(dataOn('2026-12-15', ['2026-05-04'])), [2026]);
    expect(reviewYears(dataOn('2027-03-01', ['2026-05-04'])), [2026]);
    expect(reviewYears(dataOn('2028-12-20', ['2026-05-04', '2027-01-10'])), [2026, 2027, 2028]);
    expect(reviewYears(dataOn('2026-12-20', [])), isEmpty);
    // nada antes de 2026, mesmo com um registro antigo
    expect(reviewYears(dataOn('2026-12-20', ['2024-03-01'])), [2026]);
  });
}
