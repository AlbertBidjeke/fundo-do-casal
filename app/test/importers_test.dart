import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/importers.dart';
import 'package:fundo_casal/model.dart';

Uint8List _bytes(String s, {bool latin = false}) => Uint8List.fromList(latin ? latin1.encode(s) : utf8.encode(s));

void main() {
  group('números e datas', () {
    test('valores no padrão brasileiro e inglês', () {
      expect(parseAmount('-1.234,56'), -1234.56);
      expect(parseAmount('R\$ 100,00'), 100);
      expect(parseAmount('1.500'), 1500);
      expect(parseAmount('(50,10)'), -50.10);
      expect(parseAmount('100,00 D'), -100);
      expect(parseAmount('1,234.56', dotDecimal: true), 1234.56);
      expect(parseAmount('178.571', dotDecimal: true), 178.571);
      expect(parseAmount(99.5), 99.5);
      expect(parseAmount('-'), isNull);
    });
    test('datas', () {
      expect(parseDateCell('05/11/2026'), '2026-11-05');
      expect(parseDateCell('2026-11-05 10:22:33'), '2026-11-05');
      expect(parseDateCell('05-11-2026'), '2026-11-05');
      expect(parseDateCell('20261105120000[-3:BRT]'), '2026-11-05');
      expect(parseDateCell(DateTime(2026, 11, 5)), '2026-11-05');
      expect(parseDateCell(46331), '2026-11-05'); // número de data do Excel
    });
  });

  group('banco', () {
    test('CSV com ponto e vírgula, título antes do cabeçalho e acentos em latin1', () {
      const csv = 'Extrato de conta corrente\n'
          'data;lançamento;ag./origem;valor (R\$);saldos (R\$)\n'
          '05/11/2026;APLICACAO TESOURO DIRETO;;-100,00;900,00\n'
          '06/11/2026;PIX RECEBIDO;;250,00;1.150,00\n'
          '10/11/2026;RESGATE TIT PUBL;;50,00;1.200,00\n'
          '10/11/2026;SALDO DO DIA;;;1.200,00\n';
      final r = parseBank(_bytes(csv, latin: true), 'extrato.csv');
      expect(r.rows.length, 3);
      expect(r.ignored, 1);
      expect(r.rows[0].isAporte, true);
      expect(r.rows[0].cents, 10000);
      expect(r.rows[0].suggested, true);
      expect(r.rows[1].suggested, false);
      expect(r.rows[2].isAporte, false); // resgate = saque
      expect(r.rows[2].suggested, true);
    });
    test('colunas separadas de crédito e débito', () {
      const csv = 'Data,Histórico,Crédito,Débito\n05/11/2026,Aplic. Tesouro Reserva,,"1.000,00"\n';
      final r = parseBank(_bytes(csv), 'x.csv');
      expect(r.rows.single.isAporte, true);
      expect(r.rows.single.cents, 100000);
    });
    test('OFX', () {
      const ofx = 'OFXHEADER:100\nDATA:OFXSGML\nCHARSET:1252\n\n<OFX><BANKMSGSRSV1><STMTTRNRS><STMTRS><BANKTRANLIST>\n'
          '<STMTTRN>\n<TRNTYPE>DEBIT\n<DTPOSTED>20261105120000[-3:BRT]\n<TRNAMT>-100.00\n<FITID>1\n<MEMO>APLICACAO TESOURO DIRETO\n</STMTTRN>\n'
          '<STMTTRN>\n<TRNTYPE>CREDIT\n<DTPOSTED>20261106\n<TRNAMT>250.00\n<FITID>2\n<MEMO>PIX RECEBIDO\n</STMTTRN>\n'
          '</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1></OFX>';
      final r = parseBank(_bytes(ofx), 'extrato.ofx');
      expect(r.rows.length, 2);
      expect(r.rows[0].date, '2026-11-05');
      expect(r.rows[0].cents, 10000);
      expect(r.rows[0].suggested, true);
    });
    test('PDF explica o que fazer', () {
      expect(() => parseBank(_bytes('%PDF'), 'extrato.pdf'), throwsA(isA<ImportError>()));
    });
  });

  test('B3 em Excel: só Tesouro, Reserva sugerido, outros títulos avisados', () {
    final book = Excel.createExcel();
    final s = book[book.getDefaultSheet()!];
    s.appendRow(['Entrada/Saída', 'Data', 'Movimentação', 'Produto', 'Instituição', 'Quantidade', 'Preço unitário', 'Valor da Operação']
        .map((x) => TextCellValue(x))
        .toList());
    s.appendRow([TextCellValue('Credito'), TextCellValue('05/11/2026'), TextCellValue('Compra'), TextCellValue('Tesouro Reserva'), TextCellValue('XP'), DoubleCellValue(0.5), DoubleCellValue(200), DoubleCellValue(100)]);
    s.appendRow([TextCellValue('Debito'), TextCellValue('20/11/2026'), TextCellValue('Resgate'), TextCellValue('Tesouro Reserva'), TextCellValue('XP'), DoubleCellValue(0.2), DoubleCellValue(201), TextCellValue('-')]);
    s.appendRow([TextCellValue('Credito'), TextCellValue('07/11/2026'), TextCellValue('Compra'), TextCellValue('Tesouro Selic 2029'), TextCellValue('XP'), DoubleCellValue(0.1), DoubleCellValue(15000), DoubleCellValue(1500)]);
    s.appendRow([TextCellValue('Credito'), TextCellValue('08/11/2026'), TextCellValue('Transferência - Liquidação'), TextCellValue('PETR4 - PETROBRAS'), TextCellValue('XP'), DoubleCellValue(10), DoubleCellValue(38), DoubleCellValue(380)]);
    final bytes = Uint8List.fromList(book.encode()!);
    final r = parseB3(bytes, 'movimentacao.xlsx');
    expect(r.rows.length, 3);
    expect(r.ignored, 1);
    expect(r.rows[0].isAporte, true);
    expect(r.rows[0].cents, 10000);
    expect(r.rows[0].suggested, true);
    expect(r.rows[1].isAporte, false);
    expect(r.rows[1].cents, 4020); // sem valor: quantidade x preço
    expect(r.rows[2].suggested, false);
    expect(r.rows[2].note, isNotNull);
  });

  group('Wise', () {
    test('extrato do saldo em reais', () {
      const csv = '"TransferWise ID",Date,Amount,Currency,Description,"Payment Reference","Running Balance","Exchange From","Exchange To","Exchange Rate","Payer Name","Payee Name","Payee Account Number",Merchant,"Card Last Four Digits","Card Holder Full Name",Attachment,Note,"Total fees","Exchange To Amount"\n'
          'CONVERSION-1,05-11-2026,-560.00,BRL,"Converted 560.00 BRL to 100000 CLP",,1000.00,BRL,CLP,178.571,,,,,,,,,3.50,100000\n'
          'TRANSFER-2,06-11-2026,-50.00,BRL,"Sent money to Fulano",,950.00,,,,,Fulano,12345,,,,,,0,\n';
      final r = parseWise(_bytes(csv), 'statement.csv');
      expect(r.length, 1);
      expect(r.single.currency, 'CLP');
      expect(r.single.amount, 100000);
      expect(r.single.brl, 560);
      expect(r.single.date, '2026-11-05');
    });
    test('histórico de transações: só câmbios concluídos', () {
      const csv = 'ID,Status,Direction,"Created on","Finished on","Source fee amount","Source fee currency","Target fee amount","Target fee currency","Source name","Source amount (after fees)","Source currency","Target name","Target amount (after fees)","Target currency","Exchange rate",Reference,Batch\n'
          'CONVERSION-9,COMPLETED,NEUTRAL,"2026-11-05 10:00:00","2026-11-05 10:01:00",4.00,BRL,,,"Ele",556.00,BRL,"Ele",100000,CLP,179.856,,\n'
          'CONVERSION-10,CANCELLED,NEUTRAL,"2026-11-06 10:00:00",,1.00,BRL,,,"Ele",100.00,BRL,"Ele",50,USD,0.18,,\n'
          'TRANSFER-11,COMPLETED,OUT,"2026-11-07 10:00:00","2026-11-07 10:00:00",2.00,BRL,,,"Ele",300.00,BRL,"Hotel",54000,CLP,180,,\n';
      final r = parseWise(_bytes(csv), 'transactions.csv');
      expect(r.length, 1);
      expect(r.single.brl, 560);
      expect(r.single.amount, 100000);
    });
  });

  test('reconhece o que já foi registrado', () {
    const rows = [FundRow('2026-11-05', '', true, 10000), FundRow('2026-11-20', '', true, 10000), FundRow('2026-11-21', '', false, 5000)];
    const mine = [
      Movement(id: 1, personId: 1, date: '2026-11-03', type: MoveType.aporte, cents: 10000),
      Movement(id: 2, personId: 1, date: '2026-11-21', type: MoveType.saque, cents: 5000, origin: 'compra'),
    ];
    final m = matchMovements(rows, mine);
    expect(m.keys, [0]); // o 2º aporte não reaproveita o mesmo registro; saque de compra não conta
    expect(m[0]!.id, 1);
  });
}
