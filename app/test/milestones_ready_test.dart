import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/milestones.dart';
import 'package:fundo_casal/model.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('marco atingido depois de um aporte "a confirmar" espera a confirmação; os de antes saem normalmente', () {
    const done = [
      Milestone('valor:500', 'R\$ 500 juntos', '', Icons.savings, '2026-10-31'),
      Milestone('meta:1:100', 'Viagem: chegou!', '', Icons.emoji_events, '2026-12-10'),
    ];
    const confirmed = Movement(id: 1, personId: 1, date: '2026-12-05', type: MoveType.aporte, cents: 10000);
    const pending = Movement(id: 2, personId: 1, date: '2026-12-08', type: MoveType.aporte, cents: 12000, origin: 'programado');
    const ok = Movement(id: 3, personId: 2, date: '2026-11-08', type: MoveType.aporte, cents: 12000, origin: 'programado_ok');

    expect(readyMilestones(done, const [confirmed, ok]).map((m) => m.id), ['valor:500', 'meta:1:100']);
    expect(readyMilestones(done, const [confirmed, pending, ok]).map((m) => m.id), ['valor:500']);
  });
}
