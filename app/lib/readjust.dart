// Reajuste do combinado: em janeiro, quando sai a inflação do ano, o app sugere corrigir o aporte pelo IPCA
// (ex.: com 4% de inflação, R$ 100 viram R$ 104) para ele continuar valendo o mesmo.

import 'inflation.dart';
import 'model.dart';

class Readjust {
  final int year; // ano da inflação (o que acabou)
  final String from; // AAAA-MM: primeiro mês de inflação contado (depois que o valor começou, no máximo janeiro)
  final double inflation; // fração (0,04 = 4%)
  final int fromCents, toCents;
  const Readjust(this.year, this.from, this.inflation, this.fromCents, this.toCents);

  /// O valor começou no meio do ano: a inflação contada é só a dos meses depois disso.
  bool get partialYear => !from.endsWith('-01');
}

/// Mês (AAAA-MM) em que [cents] começou a ser o aporte da pessoa: o mais antigo de uma sequência de meses com aporte
/// desse valor, voltando a partir de [lastMonth]. Um mês com aporte só de outro valor quebra a sequência; mês sem aporte não.
String? valueSince(List<Movement> moves, int personId, int cents, String lastMonth) {
  final withValue = <String>{}, other = <String>{};
  for (final m in moves) {
    if (m.personId != personId || m.type != MoveType.aporte) continue;
    final ym = m.date.substring(0, 7);
    if (ym.compareTo(lastMonth) > 0) continue;
    (m.cents == cents ? withValue : other).add(ym);
  }
  String? since;
  for (final ym in ({...withValue, ...other}.toList()..sort()).reversed) {
    if (withValue.contains(ym)) {
      since = ym;
    } else if (since != null) {
      break; // antes disso o aporte era de outro valor
    }
  }
  return since;
}

/// Sugestão de reajuste em janeiro e fevereiro de [today]: o IPCA do ano que acabou (só dos meses depois que o valor
/// começou) aplicado ao aporte de [cents], arredondado para cima em reais. null fora dessa época, antes de sair o IPCA
/// de dezembro, ou se o valor não é usado.
Readjust? readjustFor({
  required String today,
  required Map<String, double> ipca,
  required List<Movement> moves,
  required int personId,
  required int cents,
}) {
  if (cents <= 0 || int.parse(today.substring(5, 7)) > 2) return null;
  final year = int.parse(today.substring(0, 4)) - 1;
  final dec = '$year-12';
  if (!ipca.containsKey(dec)) return null;
  final since = valueSince(moves, personId, cents, dec);
  if (since == null) return null;
  final after = nextMonth(since);
  final from = after.compareTo('$year-01') < 0 ? '$year-01' : after;
  if (from.compareTo(dec) > 0) return null; // começou em dezembro: ainda não perdeu nada
  final inflation = ipcaBetween(ipca, from, dec);
  if (inflation == null || inflation <= 0) return null;
  final raw = (cents * (1 + inflation)).round(); // centavos (tira a sujeira da conta com fração)
  final to = (raw + 99) ~/ 100 * 100; // para cima, em reais
  return to <= cents ? null : Readjust(year, from, inflation, cents, to);
}
