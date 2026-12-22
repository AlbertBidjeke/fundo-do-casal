import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/milestones.dart';
import 'package:fundo_casal/model.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('modo discreto: o marco de valor e o de rendimento saem sem dinheiro no título e no detalhe', () {
    const money = [
      Milestone('valor:500', 'R\$ 500 juntos', 'O fundo do casal passou de R\$ 500.', Icons.savings, '2026-10-31'),
      Milestone('rendeu:10', 'Rendeu R\$ 10', 'O dinheiro de vocês já trabalhou R\$ 10 sozinho.', Icons.trending_up, '2026-10-31'),
    ];
    for (final m in money) {
      expect('${m.titleFor(discreet: true)} ${m.detailFor(discreet: true)}', isNot(contains('R\$')));
      expect(m.titleFor(discreet: false), m.title);
      expect(m.detailFor(discreet: false), m.detail);
    }
    const trail = Milestone('trilha:1', 'Trilha de 12 meses completa', 'Vocês encheram.', Icons.workspace_premium, '2027-10-31');
    expect(trail.titleFor(discreet: true), trail.title);
  });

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
