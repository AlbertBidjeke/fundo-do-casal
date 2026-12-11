// Contas da virada do mês (o próximo aporte) e do aniversário do fundo.
import 'business_days.dart';
import 'calc.dart';
import 'inflation.dart';
import 'model.dart';

/// O próximo aporte de quem está usando o app, para o 3º passo da virada do mês.
class NextAporte {
  /// AAAA-MM-DD: o dia da compra programada ou do lembrete (null: nenhum dos dois).
  final String? date;

  /// R$ sugerido: o da compra programada, a parte do combinado ou o primeiro botão rápido (null: nenhum).
  final double? amount;

  /// A compra programada no banco: o servidor registra sozinho no dia, "a confirmar".
  final bool programado;

  /// Já aportou este mês.
  final bool doneThisMonth;
  const NextAporte(this.date, this.amount, {this.programado = false, this.doneThisMonth = false});

  /// O dia já passou e o aporte do mês ainda não entrou.
  bool late(String today) => !doneThisMonth && date != null && date!.compareTo(today) < 0;
}

/// [share]: a parte da pessoa no combinado do mês (R$), quando as metas pedem aporte.
NextAporte nextAporte(AppData d, {double? share}) {
  final me = d.me;
  final month = d.today.substring(0, 7);
  final done = d.movements.any((m) => m.personId == me.id && m.type == MoveType.aporte && m.date.startsWith(month));
  final prog = d.programados.where((p) => p.personId == me.id).firstOrNull;
  if (prog != null) {
    final dd = prog.day.toString().padLeft(2, '0');
    return NextAporte(done ? '${nextMonth(month)}-$dd' : '$month-$dd', prog.cents / 100, programado: true, doneThisMonth: done);
  }
  final dates = me.reminderOn ? reminderDates(d.today, me.reminderDay, months: 2) : const <String>[];
  final amount = share ?? (me.quickCents.isEmpty ? null : me.quickCents.first / 100);
  return NextAporte(dates.isEmpty ? null : dates[done && dates.length > 1 ? 1 : 0], amount, doneThisMonth: done);
}

/// O primeiro aporte no fundo (AAAA-MM-DD), ou null.
String? firstAporte(AppData d) {
  String? first;
  for (final m in d.movements) {
    if (m.type == MoveType.aporte && (first == null || m.date.compareTo(first) < 0)) first = m.date;
  }
  return first;
}

/// Aniversário do fundo: quantos anos ele faz, se hoje está na semana do aniversário do primeiro aporte
/// (do dia até 6 dias depois); senão null. Quem começou em 29/02 comemora em 01/03 nos anos sem 29.
int? fundAnniversary(AppData d) {
  final first = firstAporte(d);
  if (first == null) return null;
  final f = parseIso(first), t = parseIso(d.today);
  for (var years = t.year - f.year; years >= 1 && years >= t.year - f.year - 1; years--) {
    final diff = t.difference(DateTime.utc(f.year + years, f.month, f.day)).inDays;
    if (diff >= 0 && diff < 7) return years;
  }
  return null;
}
