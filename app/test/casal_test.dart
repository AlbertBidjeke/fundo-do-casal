import 'package:flutter_test/flutter_test.dart';
import 'package:fundo_casal/couple_dates.dart';
import 'package:fundo_casal/format.dart';
import 'package:fundo_casal/model.dart';
import 'package:fundo_casal/plan.dart';
import 'package:fundo_casal/screens/couple_goals_cards.dart';
import 'package:fundo_casal/screens/love.dart';
import 'package:fundo_casal/state.dart';
import 'package:fundo_casal/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ele = Person(1, 'ele@teste', 'ele', null, 5, true, []);
const ela = Person(2, 'ela@teste', 'ela', null, 5, true, [], nickname: 'Mozinha', birthday: '03-05');

AppData _data({
  String today = '2027-01-20',
  Person me = ele,
  List<Goal> goals = const [],
  Map<String, String> config = const {},
  List<Movement> moves = const [],
  List<Reaction> reactions = const [],
  List<Wish> wishes = const [],
  List<(int, int)> secret = const [],
}) =>
    AppData(me, const [ele, ela], moves, goals, const [], config, today, const {}, const [], const {}, const [], const [], const [], const {},
        const {}, const [], null, const [], const [], wishes, reactions, secret);

Goal _goal(int id, String owner, {String? occasion, bool secret = false}) =>
    Goal(id, owner, 'Meta', 'redeem', 50000, '2027-03', false, '2027-01-01', 'BRL', null, null, null, null, null, null, secret, occasion);

void main() {
  group('datas do casal', () {
    test('próxima vez: este ano ou o que vem; 29/02 fora do bissexto cai em 01/03', () {
      expect(nextOccurrence('03-05', '2027-01-20'), '2027-03-05');
      expect(nextOccurrence('01-10', '2027-01-20'), '2028-01-10');
      expect(nextOccurrence('01-20', '2027-01-20'), '2027-01-20');
      expect(nextOccurrence('02-29', '2027-01-20'), '2027-03-01');
      expect(nextOccurrence('02-29', '2027-12-01'), '2028-02-29');
    });

    test('o aniversário da outra pessoa (com o apelido) e os anos de namoro', () {
      final list = coupleDates(_data(config: {'namoro': '2024-02-14'}));
      expect([for (final c in list) (c.label, c.date, c.occasion)], [
        ('3 anos de namoro', '2027-02-14', 'namoro:2027'),
        ('Aniversário de Mozinha', '2027-03-05', 'aniv:2:2027'),
      ]);
      // o próprio aniversário não entra: quem prepara a surpresa é a outra pessoa
      expect(coupleDates(_data(me: ela)).where((c) => c.birthday), isEmpty);
    });

    test('sugestão só até 60 dias, sem meta da mesma ocasião e sem as dispensadas', () {
      expect(dateSuggestions(_data(today: '2026-12-01'), {}), isEmpty); // 94 dias antes
      expect(dateSuggestions(_data(), {}).single.occasion, 'aniv:2:2027');
      expect(dateSuggestions(_data(goals: [_goal(1, '1', occasion: 'aniv:2:2027', secret: true)]), {}), isEmpty);
      expect(dateSuggestions(_data(), {'aniv:2:2027'}), isEmpty);
    });

    test('o celular lembra das datas (sem valores)', () {
      final items = nativeDeadlines(_data(config: {'namoro': '2024-02-14'})).where((x) => x['tipo'] == 'data').toList();
      expect(items.map((x) => (x['data'], x['nome'])), [('2027-02-14', '3 anos de namoro'), ('2027-03-05', 'Aniversário de Mozinha')]);
    });
  });

  group('pessoas', () {
    test('o apelido aparece no lugar do nome; o nome de verdade fica para os Ajustes', () {
      final p = Person.fromJson({'id': 2, 'email': 'e', 'nome': 'Ana', 'apelido': 'Mozinha', 'cor': 'roxo', 'aniversario': '03-05'});
      expect((p.name, p.realName, p.color, p.birthday), ('Mozinha', 'Ana', 'roxo', '03-05'));
      expect(Person.fromJson({'id': 2, 'email': 'e', 'nome': 'Ana', 'apelido': '  '}).name, 'Ana');
    });

    test('cores: a escolhida ou a de sempre, e nunca duas iguais', () {
      expect(personColorKeys([null, null]), ['verde', 'rosa']);
      expect(personColorKeys(['roxo', null]), ['roxo', 'rosa']);
      expect(personColorKeys([null, 'verde']), ['verde', 'rosa']);
      expect(personColorKeys(['coral', 'coral']), ['coral', 'verde']);
    });
  });

  group('meta secreta', () {
    test('a outra pessoa recebe só o id e de quem é', () {
      final d = AppData.fromJson({
        'eu': {'id': 2, 'email': 'b', 'nome': 'Ela'},
        'pessoas': [
          {'id': 1, 'email': 'a', 'nome': 'Ele'},
          {'id': 2, 'email': 'b', 'nome': 'Ela'},
        ],
        'movimentos': [],
        'metas': [],
        'metas_secretas': [
          {'id': 7, 'dono': '1'},
        ],
        'selic': [],
        'config': {},
        'hoje': '2027-01-20',
      });
      expect(d.goals, isEmpty);
      expect(d.secretGoals, [(7, 1)]);
    });

    testWidgets('o cartão diz que existe uma surpresa, sem nome nem valor', (tester) async {
      final s = AppState()..data = _data(me: ela, secret: const [(7, 1)]);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [SurpriseCard(s)]))));
      expect(find.text('Ele está preparando uma surpresa'), findsOneWidget);
      expect(find.textContaining('R\$'), findsNothing);
    });
  });

  group('carinhos', () {
    final moves = [
      const Movement(id: 1, personId: 2, date: '2027-01-02', type: MoveType.aporte, cents: 10000),
      const Movement(id: 2, personId: 2, date: '2027-01-18', type: MoveType.aporte, cents: 10000),
      const Movement(id: 3, personId: 2, date: '2027-01-19', type: MoveType.aporte, cents: 10000),
      const Movement(id: 4, personId: 1, date: '2027-01-19', type: MoveType.aporte, cents: 10000),
    ];

    test('aportes recentes da outra pessoa ainda sem carinho meu, o mais novo primeiro', () {
      final d = _data(moves: moves, reactions: const [Reaction(3, 1, '💜')]);
      expect(waitingLove(d).map((m) => m.id), [2]);
    });

    test('carinhos novos: só os que recebi depois da última vez', () {
      final d = _data(moves: moves, reactions: const [
        Reaction(4, 2, '🎉', '2027-01-19 10:00:00'),
        Reaction(4, 2, '💜', '2027-01-20 09:00:00'),
        Reaction(3, 1, '💜', '2027-01-20 09:30:00'), // o que eu mandei não conta
      ]);
      expect(newLove(d, '2027-01-19 12:00:00').map((r) => r.emoji), ['💜']);
    });
  });

  group('lista de desejos', () {
    test('os que os dois curtiram vêm primeiro; os que viraram meta, no fim', () {
      final d = _data(wishes: const [
        Wish(1, 'Sofá', null, null, 9, 1, [1, 2]),
        Wish(2, 'Show', 80000, null, null, 2, [2]),
        Wish(3, 'Praia', null, null, null, 1, [1, 2]),
      ]);
      expect(WishesCard.ordered(d).map((w) => w.title), ['Praia', 'Show', 'Sofá']);
    });

    testWidgets('com as duas curtidas aparece o botão de virar meta', (tester) async {
      SharedPreferences.setMockInitialValues({});
      discreet.value = false;
      final s = AppState()..data = _data(wishes: const [Wish(3, 'Praia', 300000, 'https://exemplo.com', null, 1, [1, 2])]);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [WishesCard(s)]))));
      expect(find.text('Praia'), findsOneWidget);
      expect(find.text('Os dois querem: virar meta'), findsOneWidget);
    });
  });
}
