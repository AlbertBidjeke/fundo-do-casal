import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../equivalent.dart';
import '../format.dart';
import '../milestones.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../undo.dart';
import '../api.dart';
import 'cartela_card.dart';
import 'couple_cards.dart';
import '../widgets.dart';
import 'summary_sheet.dart';

/// Registro rápido: um toque no valor do mês.
Future<void> showAporteSheet(BuildContext context, AppState s, {bool fromReminder = false}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _AporteSheet(s, fromReminder),
  );
  // o aporte pode ter acabado de bater um marco
  if (!context.mounted) return;
  final news = await newMilestones(s);
  if (news.isNotEmpty && context.mounted) await showCelebration(context, news);
  if (context.mounted) await celebrateCardIfDone(context, s); // o aporte pode ter riscado a última casa da cartela
}

class _AporteSheet extends StatefulWidget {
  final AppState s;
  final bool fromReminder;
  const _AporteSheet(this.s, this.fromReminder);
  @override
  State<_AporteSheet> createState() => _AporteSheetState();
}

class _AporteSheetState extends State<_AporteSheet> {
  bool _other = false;
  bool _busy = false;
  String? _error;
  MoveType _type = MoveType.aporte;
  late String _date = widget.s.data!.today;
  final _value = TextEditingController();

  Future<void> _save(MoveType type, int cents, String origin) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    // aporte extra do valor de uma casa livre da cartela: risca a casa junto
    final target = type == MoveType.aporte ? cellForAporte(widget.s.data!, cents, origin: origin) : null;
    var marked = false;
    final err = await widget.s.run((api) async {
      final id = await api.addMovement(type: type, date: _date, cents: cents, origin: origin);
      if (id != null && target != null) {
        try {
          await api.markCell(target.card.id, target.cell, movementId: id);
          marked = true;
        } on ApiError catch (_) {
          // a casa pode ter acabado de ser riscada no outro celular: o aporte fica registrado do mesmo jeito
        }
      }
    });
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    final msg = switch (type) {
      MoveType.aporte => 'Aporte de ${cents.toCentsText()} registrado${marked ? ' e casa riscada na cartela' : ''}',
      MoveType.saque => 'Saque de ${cents.toCentsText()} registrado',
      MoveType.pulo => 'Tudo bem. Mês registrado sem aporte.',
    };
    // o aporte em pedaços da próxima viagem: "Isso paga 2 refeições para os dois no Chile"
    final eq = type == MoveType.aporte ? tripEquivalent(widget.s, cents / 100) : null;
    messenger.showSnackBar(SnackBar(
      content: eq == null ? Text(msg) : Text('$msg\nIsso paga $eq.'),
      duration: Duration(seconds: eq == null ? 4 : 6),
    ));
  }

  /// O mesmo pedido do combinado do mês: a soma do que as metas do casal pedem, dividida entre os dois.
  String? _suggestion() {
    final d = widget.s.data!;
    final ask = monthlyAsk(widget.s);
    if (ask == null) return null;
    final each = money(ask.$1 / (d.people.isEmpty ? 1 : d.people.length), always: true); // a mesma conta do combinado
    return ask.$2.length == 1
        ? 'Para a meta "${ask.$2.first.name}" ficar no ritmo: $each por pessoa.'
        : 'Para as metas do casal ficarem no ritmo: $each por pessoa.';
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.s.data!;
    final t = Theme.of(context).textTheme;
    final quick = d.me.quickCents;
    final sug = _suggestion();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.fromReminder ? 'Hora do aporte de ${monthName(d.today)}' : 'Registrar', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text('Tesouro Reserva · ${dateBr(_date)}', style: t.bodyMedium?.copyWith(color: Palette.muted(context))),
          if (sug != null) ...[
            const SizedBox(height: 12),
            InfoBox(Icons.lightbulb_outline, sug, color: Palette.gold(context)),
          ],
          const SizedBox(height: 16),
          if (!_other) ...[
            if (quick.isNotEmpty)
              FilledButton.icon(
                onPressed: _busy ? null : () => _save(MoveType.aporte, quick[0], widget.fromReminder ? 'lembrete' : 'manual'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
                icon: const Icon(Icons.check_circle),
                label: Text('Aportei ${cents(quick[0])}'),
              ),
            if (quick.length > 1) ...[
              const SizedBox(height: 8),
              Row(children: [
                for (var i = 1; i < quick.length; i++) ...[
                  if (i > 1) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: _busy ? null : () => _save(MoveType.aporte, quick[i], widget.fromReminder ? 'lembrete' : 'manual'),
                      child: Text(cents(quick[i])),
                    ),
                  ),
                ],
              ]),
            ],
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _busy ? null : () => setState(() => _other = true), child: const Text('Outro valor, data ou saque')),
            TextButton(onPressed: _busy ? null : () => _save(MoveType.pulo, 0, widget.fromReminder ? 'lembrete' : 'manual'), child: const Text('Este mês não deu')),
          ] else ...[
            SegmentedButton<MoveType>(
              segments: const [
                ButtonSegment(value: MoveType.aporte, label: Text('Aporte'), icon: Icon(Icons.arrow_downward)),
                ButtonSegment(value: MoveType.saque, label: Text('Saque'), icon: Icon(Icons.arrow_upward)),
              ],
              selected: {_type},
              onSelectionChanged: (v) => setState(() => _type = v.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _value,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Valor', prefixText: 'R\$ '),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text('Data: ${dateBr(_date)}'),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: parseIso(_date).toLocal(),
                  firstDate: DateTime(2026, 5, 11),
                  lastDate: parseIso(d.today).toLocal(),
                );
                if (picked != null) setState(() => _date = isoDate(picked));
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () {
                      final c = parseCents(_value.text);
                      if (c == null || c <= 0) {
                        setState(() => _error = 'Digite um valor, por exemplo 100 ou 150,50.');
                        return;
                      }
                      _save(_type, c, 'manual');
                    },
              child: const Text('Salvar'),
            ),
          ],
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      ),
    );
  }
}

extension on int {
  String toCentsText() => cents(this);
}

/// Editar ou apagar um movimento (só o de quem registrou).
Future<void> showMovementEditor(BuildContext context, AppState s, Movement m) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _MovementEditor(s, m),
  );
}

class _MovementEditor extends StatefulWidget {
  final AppState s;
  final Movement m;
  const _MovementEditor(this.s, this.m);
  @override
  State<_MovementEditor> createState() => _MovementEditorState();
}

class _MovementEditorState extends State<_MovementEditor> {
  late MoveType _type = widget.m.type;
  late String _date = widget.m.date;
  late final _value = TextEditingController(text: widget.m.type == MoveType.pulo ? '' : (widget.m.cents / 100).toStringAsFixed(2).replaceAll('.', ','));
  bool _busy = false;
  String? _error;

  Future<void> _do(Future<String?> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await f();
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
    } else {
      Navigator.pop(context);
    }
  }

  /// Apaga e mostra "Desfazer" por alguns segundos.
  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final m = widget.m;
    int? undo;
    final err = await widget.s.run((api) async => undo = await api.deleteMovement(m.id));
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.pop(context);
    final what = switch (m.type) {
      MoveType.aporte => 'Aporte de ${m.cents.toCentsText()} apagado',
      MoveType.saque => 'Saque de ${m.cents.toCentsText()} apagado',
      MoveType.pulo => 'Registro apagado',
    };
    showUndo(messenger, widget.s, what, undo);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.s.data!;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Editar registro', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          SegmentedButton<MoveType>(
            segments: const [
              ButtonSegment(value: MoveType.aporte, label: Text('Aporte')),
              ButtonSegment(value: MoveType.saque, label: Text('Saque')),
              ButtonSegment(value: MoveType.pulo, label: Text('Não deu')),
            ],
            selected: {_type},
            onSelectionChanged: (v) => setState(() => _type = v.first),
          ),
          const SizedBox(height: 12),
          if (_type != MoveType.pulo)
            TextField(
              controller: _value,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Valor', prefixText: 'R\$ '),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text('Data: ${dateBr(_date)}'),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: parseIso(_date).toLocal(),
                firstDate: DateTime(2026, 5, 11),
                lastDate: parseIso(d.today).toLocal(),
              );
              if (picked != null) setState(() => _date = isoDate(picked));
            },
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy
                ? null
                : () {
                    final c = _type == MoveType.pulo ? 0 : parseCents(_value.text);
                    if (c == null || (_type != MoveType.pulo && c <= 0)) {
                      setState(() => _error = 'Digite um valor válido.');
                      return;
                    }
                    _do(() => widget.s.run((api) => api.editMovement(widget.m.id, type: _type, date: _date, cents: c)));
                  },
            child: const Text('Salvar'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: _busy
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Apagar este registro?'),
                        content: const Text('Ele sai dos cálculos do app. O dinheiro no banco não muda.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Apagar')),
                        ],
                      ),
                    );
                    if (ok == true) _delete();
                  },
            child: const Text('Apagar registro'),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ]),
      ),
    );
  }
}
