import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);
final _brl4 = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 4);
final _pct = NumberFormat.decimalPercentPattern(locale: 'pt_BR', decimalDigits: 1);

/// Modo discreto: esconde todos os valores em reais.
final discreet = ValueNotifier<bool>(false);

String money(double v, {bool always = false}) => discreet.value && !always ? 'R\$ ••••' : _brl.format(v);
String money4(double v) => discreet.value ? 'R\$ ••••' : _brl4.format(v);
String moneyShort(double v) {
  if (discreet.value) return '••••';
  if (v.abs() >= 1000) {
    final k = (v / 1000).toStringAsFixed(v.abs() >= 10000 ? 0 : 1).replaceAll('.', ',').replaceAll(RegExp(r',0$'), '');
    return 'R\$ $k mil';
  }
  return 'R\$ ${v.round()}';
}

String pct(double v, {bool sign = false}) => '${sign && v > 0 ? '+' : ''}${_pct.format(v)}';
String cents(int c) => _brl.format(c / 100);

const _months = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const _monthsFull = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

/// 2026-12-09 -> 09/12/2026
String dateBr(String iso) => '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';

/// 2026-12-09 -> dez/26
String monthShort(String iso) => '${_months[int.parse(iso.substring(5, 7)) - 1]}/${iso.substring(2, 4)}';

/// 2027-07 -> jul/2027
String deadlineBr(String ym) => '${_months[int.parse(ym.substring(5, 7)) - 1]}/${ym.substring(0, 4)}';

/// 2026-12-09 -> dezembro
String monthName(String iso) => _monthsFull[int.parse(iso.substring(5, 7)) - 1];

/// "1.234,56" ou "1234,5" ou "100" -> centavos
int? parseCents(String s) {
  final t = s.replaceAll('R\$', '').replaceAll(' ', '').trim();
  if (t.isEmpty) return null;
  final norm = t.contains(',') ? t.replaceAll('.', '').replaceAll(',', '.') : t;
  final v = double.tryParse(norm);
  if (v == null || v < 0) return null;
  return (v * 100).round();
}
