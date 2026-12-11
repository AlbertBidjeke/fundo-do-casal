// Aporte programado: o app registrou sozinho no dia, "a confirmar". Um toque confirma; "Não saiu" apaga (com desfazer).

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../help.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../undo.dart';
import '../widgets.dart';
import 'aporte_sheet.dart';

class PendingAportesCard extends StatelessWidget {
  final AppState s;
  const PendingAportesCard(this.s, {super.key});

  Future<void> _confirm(BuildContext context, Movement m) async {
    final messenger = ScaffoldMessenger.of(context);
    final err = await s.run((api) => api.confirmMovement(m.id));
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Confirmado. Aporte de ${monthName(m.date)} registrado.')));
  }

  Future<void> _remove(BuildContext context, Movement m) async {
    final messenger = ScaffoldMessenger.of(context);
    int? undo;
    final err = await s.run((api) async => undo = await api.deleteMovement(m.id));
    if (err != null) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    showUndo(messenger, s, 'Tudo bem: o aporte programado foi apagado.', undo);
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final list = d.movements.where((m) => m.personId == d.me.id && m.pending).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final warn = Palette.warn(context);
    return SectionCard(
      title: list.length == 1 ? 'Aporte programado a confirmar' : '${list.length} aportes programados a confirmar',
      trailing: const HelpButton(Topic.programado),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final m in list)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: warn.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.event_repeat, color: warn, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${cap(monthName(m.date))}: ${money(m.amount)}', style: numStyle(t.titleMedium)),
                    Text('Programado para ${dateBr(m.date)}. Saiu no banco?', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                  ]),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(onPressed: () => _confirm(context, m), icon: const Icon(Icons.check, size: 18), label: const Text('Confirmar')),
                ),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: () => _remove(context, m), child: const Text('Não saiu'))),
              ]),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => showMovementEditor(context, s, m), child: const Text('Saiu outro valor ou outra data')),
              ),
            ]),
          ),
      ]),
    );
  }
}
