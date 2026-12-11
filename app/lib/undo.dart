import 'package:material_ui/material_ui.dart';

import 'state.dart';

/// Depois de apagar: "[msg]" com o botão Desfazer por alguns segundos.
/// [undoId] é o número que o servidor devolveu ao apagar (ele guarda o que apagou por 1 dia).
void showUndo(ScaffoldMessengerState m, AppState s, String msg, int? undoId) {
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg),
    duration: const Duration(seconds: 8),
    persist: false, // com botão o aviso ficaria parado na tela; aqui ele some sozinho
    action: undoId == null
        ? null
        : SnackBarAction(
            label: 'Desfazer',
            onPressed: () async {
              final err = await s.run((api) => api.undo(undoId));
              m.showSnackBar(SnackBar(content: Text(err ?? 'Pronto, voltou como era.')));
            },
          ),
  ));
}
