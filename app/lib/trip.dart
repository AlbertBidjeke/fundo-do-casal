// Viagem: o que já foi comprado, o que falta, parcelas, prazos e quem pagou o quê.

import 'calc.dart';
import 'model.dart';
import 'state.dart';

const purchaseItems = <String, String>{
  'passagens': 'Passagens',
  'hospedagem': 'Hospedagem',
  'seguro': 'Seguro viagem',
  'passeios': 'Passeios',
  'moeda': 'Moeda comprada',
  'outro': 'Outro',
};

/// Uma parcela a pagar de uma compra parcelada.
class Installment {
  final Purchase purchase;
  final int number; // 1..n
  final String month; // AAAA-MM
  final double value; // R$
  const Installment(this.purchase, this.number, this.month, this.value);
}

/// Linha do "previsto × pago".
class PlanLine {
  final String label;
  final double planned, paid; // na moeda da meta
  const PlanLine(this.label, this.planned, this.paid);
  double get diff => paid - planned; // negativo = saiu mais barato
}

/// Moeda já trocada para a viagem.
class CashBought {
  final String currency;
  final double amount, brl; // quanto recebeu e quanto pagou em reais
  const CashBought(this.currency, this.amount, this.brl);
  double get avgRate => amount <= 0 ? 0 : brl / amount;
}

String _addMonths(String ym, int n) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7)) - 1 + n;
  return '${(y + m ~/ 12).toString().padLeft(4, '0')}-${(m % 12 + 1).toString().padLeft(2, '0')}';
}

/// Todas as parcelas de uma compra (à vista = nenhuma).
List<Installment> installmentsOf(Purchase p) {
  if (p.fromFund || p.installments <= 1) return const [];
  final first = p.firstInstallment ?? _addMonths(p.date.substring(0, 7), 1);
  final each = p.brl / p.installments;
  return [for (var i = 0; i < p.installments; i++) Installment(p, i + 1, _addMonths(first, i), each)];
}

class TripStatus {
  final AppState s;
  final Goal goal;
  final List<Purchase> purchases;
  TripStatus(this.s, this.goal) : purchases = s.data!.purchases.where((p) => p.goalId == goal.id).toList();

  /// Reais por 1 unidade da moeda da meta (1 se BRL; 0 sem cotação).
  double get rate => s.rate(goal.currency) ?? 0;

  /// Moeda escolhida para ver a meta e conversão de um valor na moeda da meta para ela.
  String get view => s.viewOf(goal);
  double toView(double inGoalCurrency) {
    if (view == goal.currency) return inGoalCurrency;
    return s.brlToView(goal, goal.currency == 'BRL' ? inGoalCurrency : inGoalCurrency * rate);
  }

  /// Valor da compra na moeda da meta (se foi na moeda da meta, conta o valor exato).
  double inGoal(Purchase p) => p.currency == goal.currency ? p.value : (rate <= 0 ? 0 : p.brl / rate);

  /// Valor da compra em reais, no mesmo critério da meta (moeda da meta pela cotação de hoje).
  double inBrl(Purchase p) => p.currency == goal.currency && goal.currency != 'BRL' ? p.value * rate : p.brl;

  double get paidGoal => purchases.fold(0.0, (a, p) => a + inGoal(p));
  double get paidBrl => purchases.fold(0.0, (a, p) => a + inBrl(p));
  double get fromFundBrl => purchases.where((p) => p.fromFund).fold(0.0, (a, p) => a + p.brl);

  /// Data da viagem: a da ida, ou o último dia do mês do prazo.
  String get tripDay {
    if (goal.tripDate != null) return goal.tripDate!;
    final y = int.parse(goal.deadline.substring(0, 4)), m = int.parse(goal.deadline.substring(5, 7));
    return isoDate(DateTime.utc(y, m + 1, 0));
  }

  int get daysLeft => daysBetween(s.data!.today, tripDay);

  /// Parcelas que ainda vão vencer (deste mês em diante).
  List<Installment> get upcoming {
    final now = s.data!.today.substring(0, 7);
    return [for (final p in purchases) ...installmentsOf(p).where((i) => i.month.compareTo(now) >= 0)]..sort((a, b) => a.month.compareTo(b.month));
  }

  /// Prazos de cancelamento grátis que ainda não passaram.
  List<Purchase> get deadlines =>
      purchases.where((p) => p.cancelUntil != null && p.cancelUntil!.compareTo(s.data!.today) >= 0).toList()..sort((a, b) => a.cancelUntil!.compareTo(b.cancelUntil!));

  /// Previsto (orçamento) × pago, por grupo.
  List<PlanLine> get plan {
    final b = goal.budget;
    if (b == null) return const [];
    double paid(Set<String> items) => purchases.where((p) => items.contains(p.item)).fold(0.0, (a, p) => a + inGoal(p));
    return [
      PlanLine('Passagens e seguro', b.flightsIn(rate), paid({'passagens', 'seguro'})),
      PlanLine('Hospedagem', b.lodgingTotal, paid({'hospedagem'})),
      PlanLine('Passeios e transporte', b.toursTotal, paid({'passeios'})),
    ];
  }

  /// Moeda já comprada, por moeda.
  List<CashBought> get cash {
    final by = <String, CashBought>{};
    for (final p in purchases.where((p) => p.item == 'moeda')) {
      final c = by[p.currency];
      by[p.currency] = CashBought(p.currency, (c?.amount ?? 0) + p.value, (c?.brl ?? 0) + p.brl);
    }
    return by.values.toList();
  }

  /// Quanto cada pessoa pagou do próprio bolso (compras fora do fundo).
  Map<int, double> get paidByPerson {
    final m = <int, double>{for (final x in s.data!.people) x.id: 0};
    for (final p in purchases.where((p) => !p.fromFund && p.paidBy != null)) {
      m[p.paidBy!] = (m[p.paidBy!] ?? 0) + p.brl;
    }
    return m;
  }

  /// Acerto para dividir igualmente o que foi pago por fora: (quem paga, quem recebe, quanto).
  (int, int, double)? get settlement {
    final m = paidByPerson;
    if (m.length < 2 || !goal.isCouple) return null;
    final total = m.values.fold(0.0, (a, b) => a + b);
    if (total <= 0) return null;
    final share = total / m.length;
    final sorted = m.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    final owes = sorted.first, gets = sorted.last;
    final amount = share - owes.value;
    if (amount < 0.01) return null;
    return (owes.key, gets.key, amount);
  }
}

/// Parcelas que vencem no mês [ym] (para o resumo do mês).
List<Installment> installmentsIn(AppData d, String ym) =>
    [for (final p in d.purchases) ...installmentsOf(p).where((i) => i.month == ym)];
