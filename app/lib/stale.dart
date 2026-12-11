// Dados de fora que pararam de atualizar: a Selic, o IPCA e as cotações. O app mostra desde quando.
import 'business_days.dart';
import 'calc.dart';
import 'format.dart';
import 'inflation.dart';
import 'model.dart';

/// Um dado de fora parado: qual é ('Selic', 'IPCA' ou 'Cotações') e a frase com desde quando.
class StaleData {
  final String what, text;
  const StaleData(this.what, this.text);
}

/// O que parou de atualizar. A Selic de um dia útil sai no dia útil seguinte (avisa com 3 dias úteis sem ela);
/// o IPCA de um mês sai por volta do dia 10 do mês seguinte (avisa do dia 16 em diante); as cotações o servidor
/// busca duas vezes por dia (avisa depois de 2 dias, e só se vocês usam outra moeda). [now]: a hora do celular.
List<StaleData> staleData(AppData d, {DateTime? now}) {
  final out = <StaleData>[];
  final today = parseIso(d.today);

  if (d.selic.isNotEmpty) {
    final last = d.selic.map((s) => s.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    var missing = 0;
    for (var x = parseIso(last).add(const Duration(days: 1)); x.isBefore(today); x = x.add(const Duration(days: 1))) {
      if (isBusinessDay(x)) missing++;
    }
    if (missing >= 3) {
      out.add(StaleData('Selic', 'A Selic não atualiza desde ${dateBr(last)}: o rendimento dos dias depois desse ainda não entrou.'));
    }
  }

  final month = d.today.substring(0, 7);
  final expected = today.day > 15 ? prevMonth(month) : prevMonth(prevMonth(month));
  final ipca = lastIpcaMonth(d.ipca);
  if (expected.compareTo('2026-01') >= 0 && (ipca == null || ipca.compareTo(expected) < 0)) {
    String name(String ym) => '${monthName('$ym-01')} de ${ym.substring(0, 4)}';
    out.add(StaleData(
      'IPCA',
      ipca == null
          ? 'O IPCA ainda não chegou: o de ${name(expected)} já saiu.'
          : 'O IPCA não atualiza: o último é o de ${name(ipca)}, e o de ${name(expected)} já saiu.',
    ));
  }

  final usesCurrency = d.goals.any((g) => g.currency != 'BRL' || g.currencyPlan != null) ||
      d.investments.any((i) => i.currency != null && i.currency != 'BRL');
  final at = d.ratesAt;
  if (usesCurrency && (at == null || (now ?? DateTime.now()).difference(at) > const Duration(hours: 48))) {
    final hm = at == null ? '' : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    out.add(StaleData(
      'Cotações',
      at == null
          ? 'As cotações ainda não chegaram: os valores em outras moedas ficam sem conversão.'
          : 'As cotações não atualizam desde ${dateBr(isoDate(at))} às $hm: os valores em outras moedas usam essas.',
    ));
  }
  return out;
}
