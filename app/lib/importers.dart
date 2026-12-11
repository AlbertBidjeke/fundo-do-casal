// Leitura de extratos no próprio celular:
//  - banco: OFX (todo banco exporta), CSV ou Excel (.xlsx)
//  - B3: Área do Investidor > Extratos > Movimentação, em Excel (.xlsx) ou CSV
//  - Wise: extrato em CSV (câmbios de reais para outra moeda)
// Nada do arquivo vai para o servidor. Saem só a data, o tipo e o valor das linhas marcadas.
// Descrições, nomes, CPF e números de conta ficam no aparelho.

import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';

import 'currency.dart';
import 'model.dart';

class ImportError implements Exception {
  final String message;
  const ImportError(this.message);
  @override
  String toString() => message;
}

/// Linha de banco ou B3 que pode virar aporte/saque no Tesouro Reserva.
class FundRow {
  final String date; // AAAA-MM-DD
  final String description; // só para mostrar na tela, não é enviada
  final bool isAporte;
  final int cents;
  final bool suggested; // parece ser Tesouro Reserva
  final String? note; // aviso (ex.: "outro título")
  const FundRow(this.date, this.description, this.isAporte, this.cents, {this.suggested = false, this.note});
}

/// Câmbio na Wise: reais que viraram outra moeda.
class FxRow {
  final String id, date, currency;
  final double amount, brl;
  final bool estimated; // valor em reais calculado pela taxa (o arquivo não trazia)
  const FxRow(this.id, this.date, this.currency, this.amount, this.brl, {this.estimated = false});
  double get rate => amount <= 0 ? 0 : brl / amount; // reais por 1 unidade
}

class FundImport {
  final List<FundRow> rows;
  final int ignored; // linhas de outros produtos/descrições sem valor
  const FundImport(this.rows, this.ignored);
}

/* ------------------------------------------------------------------ arquivo -> tabela */

String _ext(String name) => name.contains('.') ? name.split('.').last.toLowerCase() : '';

String _text(Uint8List bytes) {
  var b = bytes;
  if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) b = b.sublist(3);
  try {
    return utf8.decode(b);
  } on FormatException {
    return latin1.decode(b); // bancos brasileiros costumam usar Windows-1252
  }
}

/// Lê CSV (; , ou tab), respeitando aspas.
List<List<Object?>> _csv(String s) {
  final lines = s.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).take(20).toList();
  int count(String d) => lines.fold(0, (a, l) => a + d.allMatches(l).length);
  final sep = [';', ',', '\t'].reduce((a, b) => count(a) >= count(b) ? a : b);
  final rows = <List<Object?>>[];
  var row = <Object?>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == sep) {
      row.add(cell.toString().trim());
      cell.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
      row.add(cell.toString().trim());
      cell.clear();
      if (row.any((x) => '$x'.isNotEmpty)) rows.add(row);
      row = <Object?>[];
    } else {
      cell.write(c);
    }
  }
  row.add(cell.toString().trim());
  if (row.any((x) => '$x'.isNotEmpty)) rows.add(row);
  return rows;
}

/// Excel: a planilha com mais linhas. Números ficam como número e datas como DateTime.
List<List<Object?>> _xlsx(Uint8List bytes) {
  final Excel book;
  try {
    book = Excel.decodeBytes(bytes);
  } catch (_) {
    throw const ImportError('Não consegui abrir esta planilha. Tente exportar de novo, ou em CSV.');
  }
  List<List<Object?>> best = const [];
  for (final sheet in book.tables.values) {
    final rows = [
      for (final r in sheet.rows)
        [
          for (final c in r)
            switch (c?.value) {
              null => null,
              IntCellValue(:final value) => value,
              DoubleCellValue(:final value) => value,
              DateCellValue v => v.asDateTimeLocal(),
              DateTimeCellValue v => v.asDateTimeLocal(),
              TextCellValue v => v.toString().trim(),
              final v => v.toString().trim(),
            },
        ],
    ];
    if (rows.length > best.length) best = rows;
  }
  return best;
}

List<List<Object?>> _table(Uint8List bytes, String name) {
  switch (_ext(name)) {
    case 'xlsx':
      return _xlsx(bytes);
    case 'xls':
      throw const ImportError('Este é o formato antigo do Excel (.xls). Abra e salve como .xlsx, ou exporte o extrato em CSV ou OFX.');
    case 'pdf':
      throw const ImportError('PDF não dá para ler. Exporte o extrato em OFX, CSV ou Excel (o banco oferece essas opções na mesma tela).');
    default:
      return _csv(_text(bytes));
  }
}

/* ------------------------------------------------------------------ números, datas e cabeçalhos */

String _norm(Object? v) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
  const to = 'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC';
  final s = '${v ?? ''}'.trim();
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

/// Valor em número. Texto no padrão brasileiro (1.234,56) ou, com [dotDecimal], no inglês (1,234.56).
double? parseAmount(Object? v, {bool dotDecimal = false}) {
  if (v is num) return v.toDouble();
  var s = '${v ?? ''}'.trim();
  if (s.isEmpty || s == '-') return null;
  var neg = false;
  if (s.startsWith('(') && s.endsWith(')')) {
    neg = true;
    s = s.substring(1, s.length - 1);
  }
  final up = s.toUpperCase();
  if (RegExp(r'\s?D$').hasMatch(up)) {
    neg = true;
    s = s.substring(0, s.length - 1);
  } else if (RegExp(r'\s?C$').hasMatch(up)) {
    s = s.substring(0, s.length - 1);
  }
  s = s.replaceAll(RegExp(r'[^0-9,.\-]'), '');
  if (s.endsWith('-')) {
    neg = true;
    s = s.substring(0, s.length - 1);
  }
  if (s.startsWith('-')) {
    neg = !neg;
    s = s.substring(1);
  }
  if (s.isEmpty) return null;
  if (dotDecimal) {
    s = s.replaceAll(',', '');
  } else if (s.contains(',') && s.contains('.')) {
    s = s.lastIndexOf(',') > s.lastIndexOf('.') ? s.replaceAll('.', '').replaceAll(',', '.') : s.replaceAll(',', '');
  } else if (s.contains(',')) {
    s = ','.allMatches(s).length > 1 ? s.replaceAll(',', '') : s.replaceAll(',', '.');
  } else if ('.'.allMatches(s).length > 1 || RegExp(r'^\d{1,3}\.\d{3}$').hasMatch(s)) {
    s = s.replaceAll('.', ''); // 1.500 = mil e quinhentos
  }
  final n = double.tryParse(s);
  return n == null ? null : (neg ? -n : n);
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Data em AAAA-MM-DD a partir de 31/12/2025, 2025-12-31, 31-12-2025, 20251231 ou data do Excel.
String? parseDateCell(Object? v) {
  if (v is DateTime) return _iso(v);
  if (v is num && v > 20000 && v < 80000) return _iso(DateTime.utc(1899, 12, 30).add(Duration(days: v.floor())));
  final s = '${v ?? ''}'.trim();
  var m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (m != null) return '${m[1]}-${m[2]}-${m[3]}';
  m = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4})').firstMatch(s);
  if (m != null) {
    var y = int.parse(m[3]!);
    if (y < 100) y += 2000;
    final d = int.parse(m[1]!), mo = int.parse(m[2]!);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return _iso(DateTime.utc(y, mo, d));
  }
  m = RegExp(r'^(\d{4})(\d{2})(\d{2})').firstMatch(s);
  if (m != null) return '${m[1]}-${m[2]}-${m[3]}';
  return null;
}

/// Acha a linha de cabeçalho (nas primeiras 30) e o índice de cada coluna pedida.
({int header, Map<String, int> cols})? _findHeader(List<List<Object?>> t, Map<String, List<String>> aliases, List<String> required) {
  for (var r = 0; r < t.length && r < 30; r++) {
    final cells = t[r].map(_norm).toList();
    final cols = <String, int>{};
    aliases.forEach((key, names) {
      // primeiro nome exato, depois "começa com"
      var i = cells.indexWhere((c) => names.contains(c));
      if (i < 0) i = cells.indexWhere((c) => c.isNotEmpty && names.any((n) => c.startsWith(n)));
      if (i >= 0) cols[key] = i;
    });
    if (required.every(cols.containsKey)) return (header: r, cols: cols);
  }
  return null;
}

Object? _at(List<Object?> row, int? i) => i == null || i >= row.length ? null : row[i];

/* ------------------------------------------------------------------ banco */

bool _looksLikeTesouro(String desc) {
  final d = _norm(desc);
  return d.contains('tesouro') || d.contains('tit publ') || d.contains('titulo publ') || d.contains('tit. publ');
}

/// Extrato do banco: saída de dinheiro com "Tesouro" na descrição = aporte; entrada = resgate (saque).
FundImport parseBank(Uint8List bytes, String name) {
  final head = _text(bytes.length > 400 ? bytes.sublist(0, 400) : bytes).toUpperCase();
  if (_ext(name) == 'ofx' || head.contains('<OFX>') || head.contains('OFXHEADER')) return _parseOfx(_text(bytes));
  final t = _table(bytes, name);
  final h = _findHeader(t, const {
    'data': ['data', 'data lancamento', 'data do lancamento', 'data de lancamento', 'data movimento', 'data mov.', 'dt. lancamento', 'date', 'data da transacao'],
    'desc': ['descricao', 'historico', 'lancamento', 'descricao/historico', 'memo', 'detalhes', 'transacao', 'titulo', 'estabelecimento', 'description'],
    'valor': ['valor', 'valor (r\$)', 'valor r\$', 'montante', 'quantia', 'amount', 'valor da transacao'],
    'credito': ['credito', 'credito (r\$)', 'entrada', 'entradas'],
    'debito': ['debito', 'debito (r\$)', 'saida', 'saidas'],
  }, const ['data']);
  if (h == null || !(h.cols.containsKey('valor') || h.cols.containsKey('credito') || h.cols.containsKey('debito'))) {
    throw const ImportError('Não reconheci as colunas deste extrato (preciso de Data e Valor). Tente exportar em OFX, que é igual em todos os bancos.');
  }
  final rows = <FundRow>[];
  var ignored = 0;
  for (final r in t.skip(h.header + 1)) {
    final date = parseDateCell(_at(r, h.cols['data']));
    double? v = parseAmount(_at(r, h.cols['valor']));
    if (v == null || v == 0) {
      final c = parseAmount(_at(r, h.cols['credito']))?.abs() ?? 0;
      final d = parseAmount(_at(r, h.cols['debito']))?.abs() ?? 0;
      v = c > 0 ? c : (d > 0 ? -d : null);
    }
    if (date == null || v == null || v == 0) {
      ignored++;
      continue;
    }
    final desc = '${_at(r, h.cols['desc']) ?? ''}';
    rows.add(FundRow(date, desc, v < 0, (v.abs() * 100).round(), suggested: _looksLikeTesouro(desc)));
  }
  if (rows.isEmpty) throw const ImportError('Não achei lançamentos com data e valor neste arquivo.');
  return FundImport(rows, ignored);
}

FundImport _parseOfx(String s) {
  String? tag(String block, String name) => RegExp('<$name>([^<\\r\\n]*)', caseSensitive: false).firstMatch(block)?.group(1)?.trim();
  final blocks = RegExp(r'<STMTTRN>([\s\S]*?)(?=</STMTTRN>|<STMTTRN>|</BANKTRANLIST>)', caseSensitive: false).allMatches(s);
  final rows = <FundRow>[];
  for (final b in blocks) {
    final block = b.group(1)!;
    final date = parseDateCell(tag(block, 'DTPOSTED'));
    final v = parseAmount(tag(block, 'TRNAMT'), dotDecimal: !(tag(block, 'TRNAMT') ?? '').contains(','));
    if (date == null || v == null || v == 0) continue;
    final desc = [tag(block, 'MEMO'), tag(block, 'NAME')].whereType<String>().where((x) => x.isNotEmpty).join(' · ');
    rows.add(FundRow(date, desc, v < 0, (v.abs() * 100).round(), suggested: _looksLikeTesouro(desc)));
  }
  if (rows.isEmpty) throw const ImportError('Não achei lançamentos neste arquivo OFX.');
  return FundImport(rows, 0);
}

/* ------------------------------------------------------------------ B3 */

/// Área do Investidor da B3 > Extratos > Movimentação. Só entram produtos "Tesouro".
FundImport parseB3(Uint8List bytes, String name) {
  final t = _table(bytes, name);
  final h = _findHeader(t, const {
    'sentido': ['entrada/saida', 'entrada / saida', 'credito/debito'],
    'data': ['data', 'data do movimento', 'data movimentacao'],
    'mov': ['movimentacao', 'tipo de movimentacao', 'evento'],
    'produto': ['produto', 'ativo', 'titulo'],
    'qtd': ['quantidade', 'qtd'],
    'preco': ['preco unitario', 'preco'],
    'valor': ['valor da operacao', 'valor operacao', 'valor total', 'valor'],
  }, const ['data', 'produto']);
  if (h == null) {
    throw const ImportError('Não reconheci este arquivo da B3. Na Área do Investidor, vá em Extratos > Movimentação, filtre o período e baixe em Excel.');
  }
  final rows = <FundRow>[];
  var ignored = 0;
  for (final r in t.skip(h.header + 1)) {
    final product = '${_at(r, h.cols['produto']) ?? ''}';
    final p = _norm(product);
    final mov = _norm(_at(r, h.cols['mov']));
    final date = parseDateCell(_at(r, h.cols['data']));
    if (date == null || !p.contains('tesouro')) {
      if (date != null) ignored++;
      continue;
    }
    // transferências e atualizações não são dinheiro novo entrando ou saindo
    if (mov.contains('transfer') || mov.contains('atualiza') || mov.contains('cessao')) {
      ignored++;
      continue;
    }
    var v = parseAmount(_at(r, h.cols['valor']))?.abs();
    if (v == null || v == 0) {
      final q = parseAmount(_at(r, h.cols['qtd']))?.abs(), pr = parseAmount(_at(r, h.cols['preco']))?.abs();
      if (q != null && pr != null) v = q * pr;
    }
    if (v == null || v == 0) {
      ignored++;
      continue;
    }
    final dir = _norm(_at(r, h.cols['sentido']));
    final out = mov.contains('resgate') || mov.contains('venda') || mov.contains('vencimento') || mov.contains('juros') || dir.startsWith('saida') || dir.startsWith('debito');
    final reserva = p.contains('reserva');
    rows.add(FundRow(
      date,
      [product, if (mov.isNotEmpty) '${_at(r, h.cols['mov'])}'].join(' · '),
      !out,
      (v * 100).round(),
      suggested: reserva,
      note: reserva ? null : 'Outro título: o app acompanha só o Tesouro Reserva',
    ));
  }
  if (rows.isEmpty) {
    throw ImportError(ignored > 0
        ? 'Não achei movimentações do Tesouro neste extrato (havia $ignored linhas de outros produtos).'
        : 'Não achei movimentações neste arquivo.');
  }
  return FundImport(rows, ignored);
}

/* ------------------------------------------------------------------ Wise */

/// Extrato da Wise em CSV: só os câmbios de reais para as moedas da viagem.
List<FxRow> parseWise(Uint8List bytes, String name) {
  if (_ext(name) == 'pdf') throw const ImportError('PDF não dá para ler. Na Wise, baixe o extrato em CSV.');
  final t = _table(bytes, name);
  // formato "extrato de saldo"
  final a = _findHeader(t, const {
    'id': ['transferwise id', 'id transferwise', 'wise id'],
    'data': ['date', 'data'],
    'valor': ['amount', 'valor'],
    'moeda': ['currency', 'moeda'],
    'de': ['exchange from', 'cambio de'],
    'para': ['exchange to', 'cambio para'],
    'taxa': ['exchange rate', 'taxa de cambio'],
    'recebido': ['exchange to amount', 'valor convertido'],
    'tarifa': ['total fees', 'tarifas'],
  }, const ['data', 'valor', 'moeda', 'de', 'para']);
  // formato "histórico de transações"
  final b = _findHeader(t, const {
    'id': ['id'],
    'status': ['status'],
    'direcao': ['direction'],
    'data': ['finished on', 'created on'],
    'tarifa': ['source fee amount'],
    'tarifa_moeda': ['source fee currency'],
    'origem': ['source amount (after fees)', 'source amount'],
    'origem_moeda': ['source currency'],
    'destino': ['target amount (after fees)', 'target amount'],
    'destino_moeda': ['target currency'],
    'taxa': ['exchange rate'],
  }, const ['data', 'origem', 'origem_moeda', 'destino', 'destino_moeda']);
  final known = {for (final c in currencies) c.code};
  final out = <String, FxRow>{};
  if (b != null) {
    final c = b.cols;
    var i = 0;
    for (final r in t.skip(b.header + 1)) {
      i++;
      final status = _norm(_at(r, c['status']));
      if (status.isNotEmpty && !status.contains('complet')) continue;
      final dir = _norm(_at(r, c['direcao']));
      if (dir.isNotEmpty && dir != 'neutral') continue; // OUT/IN: envio ou recebimento, não câmbio de vocês
      final from = '${_at(r, c['origem_moeda']) ?? ''}'.toUpperCase(), to = '${_at(r, c['destino_moeda']) ?? ''}'.toUpperCase();
      if (from != 'BRL' || !known.contains(to)) continue;
      final date = parseDateCell(_at(r, c['data']));
      final src = parseAmount(_at(r, c['origem']), dotDecimal: true)?.abs();
      final dst = parseAmount(_at(r, c['destino']), dotDecimal: true)?.abs();
      if (date == null || src == null || dst == null || dst == 0) continue;
      final feeCur = '${_at(r, c['tarifa_moeda']) ?? 'BRL'}'.toUpperCase();
      final fee = feeCur == 'BRL' || feeCur.isEmpty ? (parseAmount(_at(r, c['tarifa']), dotDecimal: true)?.abs() ?? 0) : 0.0;
      final id = '${_at(r, c['id']) ?? 'linha$i'}';
      out[id] = FxRow(id, date, to, dst, src + fee);
    }
  } else if (a != null) {
    final c = a.cols;
    var i = 0;
    for (final r in t.skip(a.header + 1)) {
      i++;
      final from = '${_at(r, c['de']) ?? ''}'.toUpperCase(), to = '${_at(r, c['para']) ?? ''}'.toUpperCase();
      if (from != 'BRL' || !known.contains(to)) continue;
      final date = parseDateCell(_at(r, c['data']));
      final amount = parseAmount(_at(r, c['valor']), dotDecimal: true);
      final cur = '${_at(r, c['moeda']) ?? ''}'.toUpperCase();
      final rate = parseAmount(_at(r, c['taxa']), dotDecimal: true); // moeda nova por 1 real
      if (date == null || amount == null || amount == 0) continue;
      final id = '${_at(r, c['id']) ?? 'linha$i'}';
      if (cur == 'BRL') {
        // linha do saldo em reais: o valor que saiu já inclui a tarifa
        final got = parseAmount(_at(r, c['recebido']), dotDecimal: true)?.abs() ?? (rate == null ? null : amount.abs() * rate);
        if (got == null || got == 0) continue;
        out[id] = FxRow(id, date, to, got, amount.abs());
      } else if (cur == to && !out.containsKey(id)) {
        // linha do saldo na moeda nova: só usa se a do saldo em reais não estiver no arquivo
        if (rate == null || rate == 0) continue;
        final fee = parseAmount(_at(r, c['tarifa']), dotDecimal: true)?.abs() ?? 0;
        out[id] = FxRow(id, date, to, amount.abs(), amount.abs() / rate + fee, estimated: true);
      }
    }
  } else {
    throw const ImportError('Não reconheci este arquivo da Wise. No app ou site da Wise: Extratos > baixe em CSV (o extrato da conta em reais é o melhor).');
  }
  if (out.isEmpty) throw const ImportError('Não achei câmbios de reais para as moedas da viagem neste arquivo.');
  return out.values.toList()..sort((x, y) => x.date.compareTo(y.date));
}

/// Que extrato é este (arquivo compartilhado com o app)? A Wise e a B3 têm colunas próprias;
/// o resto vai como extrato do banco, que mostra a explicação certa se não for. Devolve wise, b3 ou banco.
String guessStatement(Uint8List bytes, String name) {
  final head = _text(bytes.length > 400 ? bytes.sublist(0, 400) : bytes).toUpperCase();
  if (_ext(name) == 'ofx' || head.contains('<OFX>') || head.contains('OFXHEADER')) return 'banco';
  final List<List<Object?>> t;
  try {
    t = _table(bytes, name);
  } catch (_) {
    return 'banco';
  }
  bool has(Map<String, List<String>> cols) => _findHeader(t, cols, cols.keys.toList()) != null;
  if (has(const {'de': ['exchange from', 'cambio de'], 'para': ['exchange to', 'cambio para']}) ||
      has(const {'de': ['source currency'], 'para': ['target currency']})) {
    return 'wise';
  }
  if (has(const {
    'data': ['data', 'data do movimento', 'data movimentacao'],
    'mov': ['movimentacao', 'tipo de movimentacao'],
    'produto': ['produto'],
  })) {
    return 'b3';
  }
  return 'banco';
}

/* ------------------------------------------------------------------ o que já está registrado */

int _days(String a, String b) => DateTime.parse(b).difference(DateTime.parse(a)).inDays.abs();

/// Para cada linha, o aporte/saque já registrado que parece ser o mesmo (mesmo tipo, valor próximo, até 5 dias de diferença).
Map<int, Movement> matchMovements(List<FundRow> rows, List<Movement> mine) {
  final used = <int>{};
  final out = <int, Movement>{};
  for (var i = 0; i < rows.length; i++) {
    final r = rows[i];
    final tol = (r.cents * 0.02).round().clamp(100, 100000);
    Movement? best;
    var bestScore = 1 << 30;
    for (final m in mine) {
      if (used.contains(m.id) || m.origin == 'compra') continue;
      if ((m.type == MoveType.aporte) != r.isAporte || m.type == MoveType.pulo) continue;
      final dd = _days(m.date, r.date), dv = (m.cents - r.cents).abs();
      if (dd > 5 || dv > tol) continue;
      final score = dd * 1000 + dv;
      if (score < bestScore) {
        best = m;
        bestScore = score;
      }
    }
    if (best != null) {
      used.add(best.id);
      out[i] = best;
    }
  }
  return out;
}

/// Câmbios que já viraram "moeda comprada" na viagem (mesma moeda, valor e até 3 dias).
Set<int> matchPurchases(List<FxRow> rows, List<Purchase> purchases) {
  final used = <int>{};
  final out = <int>{};
  for (var i = 0; i < rows.length; i++) {
    final r = rows[i];
    for (final p in purchases) {
      if (used.contains(p.id) || p.item != 'moeda' || p.currency != r.currency) continue;
      if ((p.value - r.amount).abs() > r.amount * 0.005 + 1 || _days(p.date, r.date) > 3) continue;
      used.add(p.id);
      out.add(i);
      break;
    }
  }
  return out;
}
