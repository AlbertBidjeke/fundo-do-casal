// Datas do casal (ideia 137): o aniversário da outra pessoa e o de namoro. Perto de cada uma, o app sugere uma meta
// (de presente, secreta; ou do jantar, do casal) e o celular lembra semanas antes, sem valores.

import 'model.dart';

/// Quantos dias antes o app sugere a meta (e o celular lembra a 21 dias, veja Deadlines.kt).
const coupleDateWindow = 60;

class CoupleDate {
  /// 'aniv:ID' (ID da pessoa) ou 'namoro'; com o ano forma a ocasião da meta ('aniv:2:2027').
  final String kind;
  /// Próximo dia (AAAA-MM-DD), hoje ou depois.
  final String date;
  final String label;
  /// Aniversário: de quem; namoro: null.
  final int? personId;
  /// Namoro: quantos anos faz nessa data.
  final int? years;
  const CoupleDate(this.kind, this.date, this.label, {this.personId, this.years});

  String get occasion => '$kind:${date.substring(0, 4)}';
  bool get birthday => personId != null;
}

/// Próxima vez (hoje ou depois de [today]) do dia [mmdd]; 29/02 fora do ano bissexto cai em 01/03.
String nextOccurrence(String mmdd, String today) {
  final m = int.parse(mmdd.substring(0, 2)), dd = int.parse(mmdd.substring(3, 5));
  String on(int y) {
    final leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
    final (mm, day) = m == 2 && dd == 29 && !leap ? (3, 1) : (m, dd);
    return '$y-${mm.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
  }

  final y = int.parse(today.substring(0, 4));
  final thisYear = on(y);
  return thisYear.compareTo(today) >= 0 ? thisYear : on(y + 1);
}

/// Dia (AAAA-MM-DD) do [mmdd] no ano [y]; 29/02 fora do ano bissexto cai em 01/03 (o servidor faz igual).
String dayInYear(int y, String mmdd) {
  final leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
  return '$y-${mmdd == '02-29' && !leap ? '03-01' : mmdd}';
}

/// Dia em que a meta secreta de aniversário se revela sozinha (ideia 138); null se ela não veio de um aniversário.
String? revealDay(AppData d, Goal g) {
  final parts = (g.occasion ?? '').split(':');
  if (!g.secret || parts.length != 3 || parts[0] != 'aniv') return null;
  final birthday = d.people.where((p) => p.id == int.tryParse(parts[1])).firstOrNull?.birthday;
  final y = int.tryParse(parts[2]);
  return birthday == null || y == null ? null : dayInYear(y, birthday);
}

int daysBetween(String a, String b) => DateTime.parse('${b}T12:00:00Z').difference(DateTime.parse('${a}T12:00:00Z')).inDays;

/// As datas do casal que a pessoa logada acompanha: o aniversário da outra pessoa e o de namoro (as duas, se informadas).
List<CoupleDate> coupleDates(AppData d) {
  final out = <CoupleDate>[];
  final partner = d.partner;
  if (partner?.birthday case final b? when b.length == 5) {
    out.add(CoupleDate('aniv:${partner!.id}', nextOccurrence(b, d.today), 'Aniversário de ${_cap(partner.name)}', personId: partner.id));
  }
  final start = d.config['namoro'];
  if (start != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(start)) {
    final next = nextOccurrence(start.substring(5), d.today);
    final years = int.parse(next.substring(0, 4)) - int.parse(start.substring(0, 4));
    if (years >= 1) out.add(CoupleDate('namoro', next, years == 1 ? '1 ano de namoro' : '$years anos de namoro', years: years));
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

/// Datas perto (até [coupleDateWindow] dias) que ainda não têm meta, tirando as que a pessoa dispensou ([dismissed]: ocasiões).
List<CoupleDate> dateSuggestions(AppData d, Set<String> dismissed) {
  final used = {for (final g in d.goals) ?g.occasion};
  return [
    for (final c in coupleDates(d))
      if (daysBetween(d.today, c.date) <= coupleDateWindow && !used.contains(c.occasion) && !dismissed.contains(c.occasion)) c,
  ];
}

/// Prazo da meta (AAAA-MM): o mês da data (nunca antes do mês de hoje).
String occasionDeadline(CoupleDate c, String today) {
  final month = c.date.substring(0, 7);
  return month.compareTo(today.substring(0, 7)) < 0 ? today.substring(0, 7) : month;
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
