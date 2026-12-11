import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../currency.dart';
import '../format.dart';
import '../importers.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

enum ImportKind { bank, b3, wise }

const _titles = {ImportKind.bank: 'Extrato do banco', ImportKind.b3: 'Extrato da B3', ImportKind.wise: 'Câmbios da Wise'};

const _howTo = {
  ImportKind.bank: 'No app ou site do banco, exporte o extrato em OFX (o melhor: é igual em todos os bancos), CSV ou Excel (.xlsx). '
      'O app procura as linhas com "Tesouro" na descrição: aplicação vira aporte e resgate vira saque.',
  ImportKind.b3: 'Na Área do Investidor da B3 (investidor.b3.com.br): Extratos > Movimentação, escolha o período e baixe em Excel. '
      'Entram as compras e os resgates do Tesouro Reserva.',
  ImportKind.wise: 'Na Wise: Conta > Extratos e relatórios > Extrato do saldo em reais, formato CSV. '
      'Cada câmbio de reais para a moeda da viagem vira "moeda comprada" na meta escolhida.',
};

void openImport(BuildContext context, AppState s, ImportKind kind, {int? goalId}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ImportPage(s, kind, goalId: goalId)));

/// Arquivo que outro app (o do banco, a Wise, os arquivos do celular) compartilhou com o Fundo do Casal:
/// descobre que extrato é e abre a importação já com ele.
void openSharedImport(BuildContext context, AppState s, String name, Uint8List bytes) {
  final kind = switch (guessStatement(bytes, name)) {
    'wise' => ImportKind.wise,
    'b3' => ImportKind.b3,
    _ => ImportKind.bank,
  };
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ImportPage(s, kind, file: (name, bytes))));
}

/// Escolher o arquivo, ver o que foi encontrado, marcar e importar. O arquivo é lido só no celular.
class ImportPage extends StatefulWidget {
  final AppState s;
  final ImportKind kind;
  final int? goalId;
  /// Arquivo que já chegou compartilhado (nome e conteúdo).
  final (String, Uint8List)? file;
  const ImportPage(this.s, this.kind, {this.goalId, this.file, super.key});
  @override
  State<ImportPage> createState() => _ImportPageState();
}

enum _Status { fresh, confirms, done, future }

class _ImportPageState extends State<ImportPage> {
  AppState get s => widget.s;
  AppData get d => s.data!;
  String? _file;
  String? _error;
  bool _busy = false;

  // banco e B3
  FundImport? _fund;
  Map<int, Movement> _match = const {};
  final Set<int> _sel = {};
  bool _showAll = false;

  // Wise
  List<FxRow>? _fx;
  Set<int> _fxDone = const {};
  late int? _goalId = widget.goalId ?? _tripGoals.firstOrNull?.id;

  List<Goal> get _tripGoals => d.goals.where((g) => g.currency != 'BRL' || g.country != null || g.budget != null).toList();

  _Status _status(int i) {
    final r = _fund!.rows[i];
    if (r.date.compareTo(d.today) > 0) return _Status.future;
    final m = _match[i];
    if (m == null) return _Status.fresh;
    return m.confirmed && m.date == r.date && m.cents == r.cents ? _Status.done : _Status.confirms;
  }

  @override
  void initState() {
    super.initState();
    final f = widget.file;
    if (f != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(f.$1, f.$2);
      });
    }
  }

  Future<void> _pick() async {
    setState(() => _error = null);
    final PlatformFile? f;
    try {
      f = await FilePicker.pickFile(dialogTitle: 'Escolha o extrato');
    } catch (_) {
      setState(() => _error = 'Não consegui abrir os arquivos do celular.');
      return;
    }
    if (f == null) return;
    final Uint8List bytes;
    try {
      bytes = await f.readAsBytes();
    } catch (_) {
      setState(() => _error = 'Não consegui ler este arquivo.');
      return;
    }
    await _load(f.name, bytes);
  }

  /// Lê o extrato (escolhido ou compartilhado) e marca o que parece novo.
  Future<void> _load(String name, Uint8List bytes) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.kind == ImportKind.wise) {
        final rows = parseWise(bytes, name);
        final goal = d.goals.where((g) => g.id == _goalId).firstOrNull;
        setState(() {
          _fx = rows;
          _fxDone = goal == null ? const {} : matchPurchases(rows, d.purchases.where((p) => p.goalId == goal.id).toList());
          _sel
            ..clear()
            ..addAll([for (var i = 0; i < rows.length; i++) if (!_fxDone.contains(i)) i]);
        });
      } else {
        final r = widget.kind == ImportKind.bank ? parseBank(bytes, name) : parseB3(bytes, name);
        final mine = d.movements.where((m) => m.personId == d.me.id).toList();
        setState(() {
          _fund = r;
          _match = matchMovements(r.rows, mine);
          _sel
            ..clear()
            ..addAll([
              for (var i = 0; i < r.rows.length; i++)
                if (r.rows[i].suggested && (_status(i) == _Status.fresh || _status(i) == _Status.confirms)) i,
            ]);
          _showAll = false;
        });
      }
      setState(() => _file = name);
    } on ImportError catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Não consegui ler este arquivo. Confira se é o extrato certo (veja as dicas acima).');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFund() async {
    final rows = _fund!.rows;
    final novos = <Map<String, Object?>>[], confirmar = <Map<String, Object?>>[];
    for (final i in _sel) {
      final r = rows[i];
      switch (_status(i)) {
        case _Status.fresh:
          novos.add({'tipo': r.isAporte ? 'aporte' : 'saque', 'data': r.date, 'valor_centavos': r.cents});
        case _Status.confirms:
          confirmar.add({'id': _match[i]!.id, 'data': r.date, 'valor_centavos': r.cents});
        case _Status.done || _Status.future:
          break;
      }
    }
    if (novos.isEmpty && confirmar.isEmpty) return;
    setState(() => _busy = true);
    final err = await s.run((api) => api.importStatement(widget.kind == ImportKind.b3 ? 'b3' : 'banco', novos, confirmar));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text([
        if (novos.isNotEmpty) '${novos.length} ${novos.length == 1 ? 'lançamento importado' : 'lançamentos importados'}',
        if (confirmar.isNotEmpty) '${confirmar.length} ${confirmar.length == 1 ? 'registro confirmado' : 'registros confirmados'}',
      ].join(' e ')),
    ));
  }

  Future<void> _importFx() async {
    final goal = d.goals.where((g) => g.id == _goalId).firstOrNull;
    if (goal == null) return;
    setState(() => _busy = true);
    var ok = 0;
    String? err;
    for (final i in _sel.toList()..sort()) {
      final r = _fx![i];
      err = await s.api.savePurchase(null, {
        'meta_id': goal.id,
        'item': 'moeda',
        'descricao': 'Câmbio na Wise',
        'data': r.date,
        'moeda': r.currency,
        'valor': r.amount,
        'valor_brl_centavos': (r.brl * 100).round(),
        'origem': 'fora',
        'pago_por': d.me.id,
      }).then((_) => null, onError: (Object e) => '$e');
      if (err != null) break;
      ok++;
    }
    await s.refresh();
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = ok == 0 ? err : '$ok importados; o próximo deu erro: $err');
      return;
    }
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$ok ${ok == 1 ? 'câmbio importado' : 'câmbios importados'} em ${goal.name}.')));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final wise = widget.kind == ImportKind.wise;
    final count = _sel.length;
    final canImport = !_busy && count > 0 && (wise ? _fx != null && _goalId != null : _fund != null);
    return Scaffold(
      appBar: AppBar(title: Text(_titles[widget.kind]!)),
      bottomNavigationBar: (_fund != null || _fx != null)
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: canImport ? (wise ? _importFx : _importFund) : null,
                  icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_done),
                  label: Text(count == 0 ? 'Marque o que importar' : 'Importar $count ${count == 1 ? 'linha' : 'linhas'}'),
                ),
              ),
            )
          : null,
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        SectionCard(
          title: 'Como baixar o arquivo',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_howTo[widget.kind]!, style: t.bodyMedium),
            const SizedBox(height: 12),
            InfoBox(
              Icons.lock_outline,
              wise
                  ? 'O arquivo é lido aqui no celular. Vão para o app só a data, a moeda, o valor e a cotação de cada câmbio; nomes e contas ficam de fora.'
                  : 'O arquivo é lido aqui no celular. Vão para o app só a data, o tipo e o valor das linhas marcadas; descrições, nomes e contas ficam de fora. '
                      'Os lançamentos entram no seu nome: cada um importa o próprio extrato.',
              color: Palette.gain(context),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.upload_file),
              label: Text(_file == null ? 'Escolher arquivo' : 'Trocar arquivo ($_file)', overflow: TextOverflow.ellipsis),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InfoBox(Icons.error_outline, _error!, color: Theme.of(context).colorScheme.error),
            ],
          ]),
        ),
        if (wise) ..._wiseBody(context),
        if (!wise && _fund != null) ..._fundBody(context, muted),
      ]),
    );
  }

  /* ---------------- banco e B3 */

  List<Widget> _fundBody(BuildContext context, Color muted) {
    final t = Theme.of(context).textTheme;
    final rows = _fund!.rows;
    final visible = [for (var i = 0; i < rows.length; i++) if (_showAll || rows[i].suggested || _match.containsKey(i)) i];
    return [
      SectionCard(
        title: 'Encontrado no arquivo',
        trailing: TextButton(
          onPressed: () => setState(() => _showAll = !_showAll),
          child: Text(_showAll ? 'Só Tesouro' : 'Mostrar todas (${rows.length})'),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (visible.isEmpty)
            Text('Nenhuma linha com "Tesouro" na descrição. Toque em "Mostrar todas" para escolher à mão.', style: t.bodyMedium?.copyWith(color: muted)),
          for (final i in visible) _fundTile(context, i),
          if (_fund!.ignored > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('${_fund!.ignored} linhas sem valor ou de outros produtos ficaram de fora.', style: t.bodySmall?.copyWith(color: muted)),
            ),
        ]),
      ),
    ];
  }

  Widget _fundTile(BuildContext context, int i) {
    final r = _fund!.rows[i];
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final st = _status(i);
    final m = _match[i];
    final enabled = st == _Status.fresh || st == _Status.confirms;
    final info = switch (st) {
      _Status.fresh => r.note ?? 'Novo ${r.isAporte ? 'aporte' : 'saque'}',
      _Status.confirms => 'Confirma o que você registrou em ${dateBr(m!.date)} (${money(m.amount)})',
      _Status.done => 'Já importado',
      _Status.future => 'Data futura (agendado): importe depois que acontecer',
    };
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: _sel.contains(i),
      onChanged: enabled ? (v) => setState(() => v! ? _sel.add(i) : _sel.remove(i)) : null,
      title: Row(children: [
        Expanded(child: Text(r.description.isEmpty ? (r.isAporte ? 'Aporte' : 'Saque') : r.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium)),
        const SizedBox(width: 8),
        Text('${r.isAporte ? '+' : '−'}${money(r.cents / 100)}', style: numStyle(t.bodyMedium, color: r.isAporte ? Palette.gain(context) : null)),
      ]),
      subtitle: Text('${dateBr(r.date)} · ${r.isAporte ? 'aporte' : 'saque'} · $info',
          style: t.bodySmall?.copyWith(color: st == _Status.confirms ? Palette.gold(context) : muted)),
    );
  }

  /* ---------------- Wise */

  List<Widget> _wiseBody(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final goals = _tripGoals;
    if (goals.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(16),
          child: InfoBox(Icons.flag_outlined, 'Crie primeiro uma meta de viagem (com a bandeira do país ou a moeda) para guardar os câmbios nela.', color: Palette.gold(context)),
        ),
      ];
    }
    return [
      SectionCard(
        title: 'Para qual viagem',
        child: DropdownButtonFormField<int>(
          initialValue: _goalId,
          decoration: const InputDecoration(labelText: 'Meta'),
          items: [
            for (final g in goals)
              DropdownMenuItem(value: g.id, child: Text('${g.country != null ? '${flagOf(g.country!)}  ' : ''}${g.name}')),
          ],
          onChanged: (v) => setState(() {
            _goalId = v;
            if (_fx != null) {
              _fxDone = matchPurchases(_fx!, d.purchases.where((p) => p.goalId == v).toList());
              _sel.removeAll(_fxDone);
            }
          }),
        ),
      ),
      if (_fx != null)
        SectionCard(
          title: 'Câmbios encontrados',
          child: Column(children: [
            for (var i = 0; i < _fx!.length; i++)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _sel.contains(i),
                onChanged: _fxDone.contains(i) ? null : (v) => setState(() => v! ? _sel.add(i) : _sel.remove(i)),
                title: Row(children: [
                  Text(currencyOf(_fx![i].currency)?.flag ?? ''),
                  const SizedBox(width: 8),
                  Expanded(child: Text(inCurrency(_fx![i].amount, _fx![i].currency), style: numStyle(t.bodyMedium))),
                  Text(money(_fx![i].brl), style: numStyle(t.bodyMedium)),
                ]),
                subtitle: Text(
                  [
                    dateBr(_fx![i].date),
                    'R\$ ${rateText(_fx![i].rate)} por ${_fx![i].currency}',
                    if (_fx![i].estimated) 'valor em reais calculado pela taxa',
                    if (_fxDone.contains(i)) 'já está na viagem',
                  ].join(' · '),
                  style: t.bodySmall?.copyWith(color: muted),
                ),
              ),
          ]),
        ),
    ];
  }
}
