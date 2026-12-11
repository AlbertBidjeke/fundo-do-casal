// Dias úteis para o lembrete no dia do salário: sem sábado, domingo e feriado nacional.
// Feriados nacionais em que os bancos não abrem (calendário da ANBIMA), calculados no celular, sem internet.

import 'calc.dart';

/// Domingo de Páscoa do ano (algoritmo de Meeus/Jones/Butcher).
DateTime easter(int year) {
  final a = year % 19, b = year ~/ 100, c = year % 100, d = b ~/ 4, e = b % 4;
  final f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3, h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final x = h + l - 7 * m + 114;
  return DateTime.utc(year, x ~/ 31, x % 31 + 1);
}

final _holidays = <int, Set<String>>{};

/// Feriados nacionais do ano (AAAA-MM-DD): os de data fixa, Carnaval, Sexta-feira Santa e Corpus Christi.
Set<String> holidays(int year) => _holidays[year] ??= () {
  final p = easter(year);
  String shift(int days) => isoDate(p.add(Duration(days: days)));
  return {
    for (final md in ['01-01', '04-21', '05-01', '09-07', '10-12', '11-02', '11-15', '11-20', '12-25']) '$year-$md',
    shift(-48), // segunda de Carnaval
    shift(-47), // terça de Carnaval
    shift(-2), // Sexta-feira Santa
    shift(60), // Corpus Christi
  };
}();

bool isBusinessDay(DateTime d) => d.weekday <= DateTime.friday && !holidays(d.year).contains(isoDate(d));

/// Dia do lembrete, como fica guardado: 1 a 28 = dia fixo do mês; 101 a 105 = 1º a 5º dia útil; 199 = último dia útil.
const lastBusinessDay = 199;
bool isBusinessCode(int code) => code > 100;

/// A data do lembrete no mês ([month] pode passar de 12: vira o ano seguinte).
DateTime reminderDate(int year, int month, int code) {
  if (code == lastBusinessDay) {
    var d = DateTime.utc(year, month + 1, 0);
    while (!isBusinessDay(d)) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }
  if (!isBusinessCode(code)) return DateTime.utc(year, month, code.clamp(1, 28));
  final n = (code - 100).clamp(1, 5);
  var d = DateTime.utc(year, month, 1);
  var count = 0;
  while (true) {
    if (isBusinessDay(d) && ++count == n) return d;
    d = d.add(const Duration(days: 1));
  }
}

/// As datas do lembrete (AAAA-MM-DD) a partir do mês de [from], uma por mês. O celular agenda a próxima que ainda não passou.
List<String> reminderDates(String from, int code, {int months = 24}) {
  final f = parseIso(from);
  return [for (var k = 0; k < months; k++) isoDate(reminderDate(f.year, f.month + k, code))];
}

/// "Dia 5", "5º dia útil", "Último dia útil".
String reminderLabel(int code) => code == lastBusinessDay
    ? 'Último dia útil'
    : isBusinessCode(code)
    ? '${code - 100}º dia útil'
    : 'Dia $code';
