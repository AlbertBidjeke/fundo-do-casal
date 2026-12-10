import 'calc.dart';
import 'format.dart';

/// Quão perto está o prazo: tranquilo, chegando (últimos 3 meses) ou vencido.
enum DeadlineTone { ok, soon, passed }

/// Prazo de uma meta pronto para a tela: "jul/2027" + "faltam 7 meses".
class DeadlineInfo {
  final String when, left;
  final DeadlineTone tone;
  final int days; // dias até o prazo (negativo: já passou)
  const DeadlineInfo(this.when, this.left, this.tone, this.days);
}

/// Último dia do mês AAAA-MM, em AAAA-MM-DD.
String lastDayOf(String ym) => isoDate(DateTime.utc(int.parse(ym.substring(0, 4)), int.parse(ym.substring(5, 7)) + 1, 0));

/// "faltam 7 meses", "falta 1 ano e 2 meses", "faltam 45 dias"... Até 60 dias conta em dias.
String timeLeft(String today, String end) {
  final days = daysBetween(today, end);
  if (days < 0) return 'prazo passou';
  if (days == 0) return 'é hoje';
  if (days <= 60) return days == 1 ? 'falta 1 dia' : 'faltam $days dias';
  final t = parseIso(today), e = parseIso(end);
  var months = (e.year - t.year) * 12 + e.month - t.month;
  if (e.day < t.day) months--; // mês ainda não completo
  final y = months ~/ 12, m = months % 12;
  String plural(int n, String one, String many) => n == 1 ? '1 $one' : '$n $many';
  final text = [if (y > 0) plural(y, 'ano', 'anos'), if (m > 0) plural(m, 'mês', 'meses')].join(' e ');
  return '${months == 1 || (m == 0 && y == 1) ? 'falta' : 'faltam'} $text';
}

/// Prazo da meta: o dia da ida (viagem com data) ou o fim do mês do prazo.
DeadlineInfo deadlineInfo(String today, String deadline, {String? tripDate}) {
  final end = tripDate ?? lastDayOf(deadline);
  final days = daysBetween(today, end);
  final tone = days < 0 ? DeadlineTone.passed : days <= 92 ? DeadlineTone.soon : DeadlineTone.ok;
  return DeadlineInfo(tripDate != null ? 'ida ${dateBr(tripDate)}' : deadlineBr(deadline), timeLeft(today, end), tone, days);
}
