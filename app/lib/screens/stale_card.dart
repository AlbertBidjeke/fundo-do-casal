import 'package:material_ui/material_ui.dart';

import '../stale.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Aviso no topo quando a Selic, o IPCA ou as cotações param de atualizar, com desde quando.
class StaleDataCard extends StatelessWidget {
  final AppState s;
  const StaleDataCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final list = staleData(s.data!);
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: InfoBox(
        Icons.sync_problem,
        '${list.map((e) => e.text).join('\n')}\nO servidor tenta de novo sozinho todos os dias.',
        color: Palette.warn(context),
      ),
    );
  }
}
