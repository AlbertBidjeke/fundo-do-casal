import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../currency.dart';
import '../destination.dart';
import '../format.dart';
import '../model.dart';
import '../photos.dart';
import '../pieces.dart';
import '../plan.dart';
import '../state.dart';
import '../theme.dart';
import '../trip.dart';
import '../undo.dart';
import '../widgets.dart';
import 'converter.dart';
import 'goals.dart';
import 'import_page.dart';
import 'tips.dart';
import 'trip_pieces.dart';
import 'trip_plan.dart';

const _itemIcons = <String, IconData>{
  'passagens': Icons.flight_takeoff,
  'hospedagem': Icons.hotel_outlined,
  'seguro': Icons.health_and_safety_outlined,
  'passeios': Icons.hiking,
  'moeda': Icons.currency_exchange,
  'outro': Icons.shopping_bag_outlined,
};

void openTrip(BuildContext context, AppState s, Goal g) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TripPage(s, g.id)));

/// Tela da viagem: contagem regressiva, o que já foi pago, o que falta, parcelas, prazos e acerto do casal.
class TripPage extends StatefulWidget {
  final AppState s;
  final int goalId;
  const TripPage(this.s, this.goalId, {super.key});
  @override
  State<TripPage> createState() => _TripPageState();
}

class _TripPageState extends State<TripPage> {
  AppState get s => widget.s;
  bool _fabWide = true;

  @override
  void initState() {
    super.initState();
    s.addListener(_changed);
    discreet.addListener(_changed);
  }

  @override
  void dispose() {
    s.removeListener(_changed);
    discreet.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data;
    final g = d?.goals.where((x) => x.id == widget.goalId).firstOrNull;
    if (d == null || g == null) return Scaffold(appBar: AppBar(), body: const Center(child: Text('Meta não encontrada.')));
    final trip = TripStatus(s, g);
    final t = Theme.of(context).textTheme;
    final cur = g.currency;
    String inGoal(double v) => discreet.value ? '${trip.view} ••••' : inCurrency(trip.toView(v), trip.view);
    final target = s.goalTarget(g);
    final linked = s.investedFor(g); // outros investimentos marcados para esta meta
    final inFund = s.goalFund(g) + linked; // só a parte desta meta no fundo (as outras metas têm a delas)
    final rate = trip.rate;
    final fundGoal = cur == 'BRL' ? inFund : (rate <= 0 ? 0.0 : inFund / rate);
    final secured = trip.paidGoal + fundGoal;
    final missing = (target - secured).clamp(0, double.infinity).toDouble();
    final days = trip.daysLeft;
    final flag = g.country == null ? null : flagOf(g.country!);
    // clima de viagem: perto da ida, o destaque ganha as cores da bandeira do destino
    final dest = destination.value;
    final heroColors = (dest != null && dest.country == tripCountry(g) ? flagGradient(dest.country) : null) ?? Palette.hero(2);
    final gain = Palette.gain(context), gold = Palette.gold(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(g.name),
        actions: [
          CurrencyViewButton(s, g),
          if (localCurrency(g) case final local?)
            IconButton(
              tooltip: 'Conversor de moedas',
              onPressed: () => showConverter(context, s, currency: local),
              icon: const Icon(Icons.currency_exchange),
            ),
          IconButton(tooltip: 'Editar meta', onPressed: () => showGoalEditor(context, s, g), icon: const Icon(Icons.edit_outlined)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        tooltip: 'Registrar compra',
        isExtended: _fabWide,
        onPressed: () => showPurchaseEditor(context, s, g, null),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Registrar compra'),
      ),
      body: NotificationListener<UserScrollNotification>(
        onNotification: (n) {
          final wide = switch (n.direction) {
            ScrollDirection.reverse => false,
            ScrollDirection.forward => true,
            ScrollDirection.idle => n.metrics.pixels <= 0 ? true : _fabWide,
          };
          if (n.metrics.axis == Axis.vertical && wide != _fabWide) setState(() => _fabWide = wide);
          return false;
        },
        child: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 104), children: [
          // destaque: contagem regressiva e quanto já está garantido (com a foto da meta no fundo, se tiver)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: GoalPhotoBuilder(s, g.id, builder: (context, photo) => Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(colors: heroColors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                image: photo == null
                    ? null
                    : DecorationImage(
                        image: photo,
                        fit: BoxFit.cover,
                        // escurece a foto para os números brancos continuarem legíveis
                        colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.5), BlendMode.darken),
                      ),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (flag != null) Text(flag, style: const TextStyle(fontSize: 28)),
                  if (flag != null) const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      days > 1 ? 'Faltam $days dias' : days == 1 ? 'É amanhã!' : days == 0 ? 'É hoje! Boa viagem' : 'Viagem feita',
                      style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  ),
                ]),
                Text(g.tripDate != null ? 'Ida em ${dateBr(g.tripDate!)}' : g.deadline == null
                    ? 'Sem data ainda · defina a data da ida em Editar'
                    : 'Prazo: ${deadlineBr(g.deadline!)} · defina a data da ida em Editar',
                    style: t.bodySmall?.copyWith(color: Colors.white70)),
                const SizedBox(height: 18),
                Text('Garantido', style: t.labelLarge?.copyWith(color: Colors.white70)),
                Text('${inGoal(secured)} de ${inGoal(target)}', style: numStyle(t.titleLarge, color: Colors.white)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: Stack(children: [
                    LinearProgressIndicator(
                      value: target <= 0 ? 0 : (secured / target).clamp(0, 1),
                      minHeight: 10,
                      color: Colors.white.withValues(alpha: 0.45),
                      backgroundColor: Colors.white.withValues(alpha: 0.15),
                    ),
                    LinearProgressIndicator(
                      value: target <= 0 ? 0 : (trip.paidGoal / target).clamp(0, 1),
                      minHeight: 10,
                      color: Colors.white,
                      backgroundColor: Colors.transparent,
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _white(context, 'Já pago', inGoal(trip.paidGoal))),
                  Expanded(child: _white(context, linked > 0 ? 'Guardado' : 'No fundo', inGoal(fundGoal))),
                  Expanded(child: _white(context, 'Falta', inGoal(missing))),
                ]),
              ]),
            )),
          ),

          // a viagem em pedaços: passagens, noites, refeições... ganhando cor conforme o dinheiro entra
          if (piecesOf(trip, fundGoal) case final pieces?) TripPiecesCard(trip, pieces),

          // linha do tempo até a ida, com os prazos
          if (days > 0) _TimelineCard(s, g, trip),

          // previsto × pago
          if (trip.plan.isNotEmpty) _PlanCard(s, g, trip),

          // prazos de cancelamento grátis
          if (trip.deadlines.isNotEmpty)
            SectionCard(
              title: 'Cancelamento grátis',
              child: Column(children: [
                for (final p in trip.deadlines)
                  _row(
                    context,
                    Icons.event_busy_outlined,
                    p.description,
                    'até ${dateBr(p.cancelUntil!)} · ${_daysText(daysBetween(d.today, p.cancelUntil!))}',
                    color: daysBetween(d.today, p.cancelUntil!) <= 3 ? Theme.of(context).colorScheme.error : gold,
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('O celular avisa 3 dias antes de cada prazo.', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                ),
              ]),
            ),

          // o que fazer antes de viajar
          ChecklistCard(s, g),

          // comprar a moeda aos poucos
          if (isAbroad(g) || g.currencyPlan != null) CurrencyPlanCard(s, g),

          // gorjeta, tomadas, dinheiro, frases... (sem internet)
          if (tripCountry(g) case final country?) CountryTipsCard(country),

          // parcelas
          if (trip.upcoming.isNotEmpty)
            SectionCard(
              title: 'Próximas parcelas',
              trailing: Text(money(trip.upcoming.fold(0.0, (a, i) => a + i.value)), style: numStyle(t.titleSmall)),
              child: Column(children: [
                for (final i in trip.upcoming.take(8))
                  _row(context, Icons.credit_card, '${i.purchase.description} · ${i.number}/${i.purchase.installments}',
                      '${monthShort('${i.month}-01')} · ${cap(d.person(i.purchase.paidBy ?? d.me.id).name)}',
                      value: money(i.value)),
                if (trip.upcoming.length > 8)
                  Padding(padding: const EdgeInsets.only(top: 6), child: Text('+ ${trip.upcoming.length - 8} parcelas', style: t.bodySmall)),
              ]),
            ),

          // moeda já trocada
          if (trip.cash.isNotEmpty)
            SectionCard(
              title: 'Dinheiro já trocado',
              child: Column(children: [
                for (final c in trip.cash) _cashRow(context, c),
              ]),
            ),

          // quem pagou
          if (trip.purchases.isNotEmpty && d.people.length > 1) _WhoPaidCard(s, g, trip),

          // lista de compras
          SectionCard(
            title: 'Compras',
            trailing: TextButton.icon(
              onPressed: () => openImport(context, s, ImportKind.wise, goalId: g.id),
              icon: const Icon(Icons.currency_exchange, size: 18),
              label: const Text('Importar da Wise'),
            ),
            child: trip.purchases.isEmpty
                ? Text('Nada comprado ainda. Toque em "Registrar compra" quando comprar a passagem, o hotel ou trocar dinheiro.',
                    style: t.bodyMedium?.copyWith(color: Palette.muted(context)))
                : Column(children: [
                    for (final p in trip.purchases.reversed)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => showPurchaseEditor(context, s, g, p),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(color: Palette.soft(context), borderRadius: BorderRadius.circular(12)),
                              child: Icon(_itemIcons[p.item] ?? Icons.shopping_bag_outlined, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(p.description, style: t.bodyLarge),
                                Text(
                                  [
                                    dateBr(p.date),
                                    p.fromFund ? 'do fundo' : cap(d.person(p.paidBy ?? d.me.id).name),
                                    if (p.installments > 1) '${p.installments}x',
                                  ].join(' · '),
                                  style: t.bodySmall?.copyWith(color: Palette.muted(context)),
                                ),
                              ]),
                            ),
                            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Text(p.currency == 'BRL' ? money(p.brl) : (discreet.value ? '${p.currency} ••••' : inCurrency(p.value, p.currency)),
                                  style: numStyle(t.bodyLarge)),
                              if (p.currency != 'BRL') Text(money(p.brl), style: numStyle(t.bodySmall, weight: FontWeight.w400, color: Palette.muted(context))),
                            ]),
                          ]),
                        ),
                      ),
                  ]),
          ),
          if (missing <= 0 && trip.purchases.isNotEmpty)
            Padding(padding: const EdgeInsets.all(16), child: InfoBox(Icons.celebration_outlined, 'Tudo garantido para a viagem!', color: gain)),
        ]),
        ),
      ),
    );
  }

  static String _daysText(int n) => n == 0 ? 'é hoje' : n == 1 ? 'falta 1 dia' : 'faltam $n dias';

  Widget _white(BuildContext context, String label, String value) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: t.bodySmall?.copyWith(color: Colors.white70)),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: numStyle(t.titleSmall, color: Colors.white))),
    ]);
  }

  Widget _row(BuildContext context, IconData icon, String title, String subtitle, {String? value, Color? color}) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Icon(icon, size: 20, color: color ?? Palette.muted(context)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.bodyMedium),
            Text(subtitle, style: t.bodySmall?.copyWith(color: color ?? Palette.muted(context))),
          ]),
        ),
        if (value != null) Text(value, style: numStyle(t.bodyMedium)),
      ]),
    );
  }

  Widget _cashRow(BuildContext context, CashBought c) {
    final t = Theme.of(context).textTheme;
    final today = s.rate(c.currency);
    final diff = today == null || c.avgRate <= 0 ? null : today / c.avgRate - 1;
    final info = currencyOf(c.currency);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(info?.flag ?? '', style: const TextStyle(fontSize: 22)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(discreet.value ? '${c.currency} ••••' : inCurrency(c.amount, c.currency), style: numStyle(t.bodyLarge)),
            Text('Pagaram ${money(c.brl)} · média R\$ ${rateText(c.avgRate)}', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
            if (diff != null)
              Text(
                diff >= 0
                    ? 'Hoje está ${(diff * 100).toStringAsFixed(1).replaceAll('.', ',')}% mais caro: compraram bem.'
                    : 'Hoje está ${(-diff * 100).toStringAsFixed(1).replaceAll('.', ',')}% mais barato que a média de vocês.',
                style: t.bodySmall?.copyWith(color: diff >= 0 ? Palette.gain(context) : Palette.muted(context)),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Previsto no orçamento × pago de verdade, com o botão para levar os valores reais ao orçamento.
enum _Kind { task, done, late, cancel }

class _Event {
  final String date, label;
  final _Kind kind;
  const _Event(this.date, this.label, this.kind);
}

/// Linha do tempo de hoje até a ida: tarefas do checklist com prazo e prazos de cancelamento grátis.
class _TimelineCard extends StatelessWidget {
  final AppState s;
  final Goal g;
  final TripStatus trip;
  const _TimelineCard(this.s, this.g, this.trip);

  static const _monthNames = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = Palette.muted(context);
    final today = d.today, end = trip.tripDay;
    final total = daysBetween(today, end);
    final events = <_Event>[
      for (final c in d.checklist)
        if (c.goalId == g.id && c.deadline != null && c.deadline!.compareTo(end) <= 0 && !(c.done && c.deadline!.compareTo(today) < 0))
          _Event(
            c.deadline!,
            c.item,
            c.done
                ? _Kind.done
                : c.deadline!.compareTo(today) < 0
                ? _Kind.late
                : _Kind.task,
          ),
      for (final p in trip.deadlines)
        if (p.cancelUntil!.compareTo(end) <= 0) _Event(p.cancelUntil!, 'Cancelar grátis: ${p.description}', _Kind.cancel),
    ]..sort((a, b) => a.date.compareTo(b.date));
    final late = events.where((e) => e.kind == _Kind.late).toList();
    final next = events.where((e) => e.kind == _Kind.task || e.kind == _Kind.cancel).firstOrNull;
    Color colorOf(_Kind k) => switch (k) {
      _Kind.done => Palette.gain(context),
      _Kind.late => Palette.loss(context),
      _Kind.task => Palette.gold(context),
      _Kind.cancel => cs.primary,
    };
    Widget dot(_Kind k, {double size = 12}) {
      final c = colorOf(k);
      if (k == _Kind.cancel) {
        return Transform.rotate(
          angle: 0.785398,
          child: Container(
            width: size * 0.8,
            height: size * 0.8,
            decoration: BoxDecoration(
              color: Palette.card(context),
              border: Border.all(color: c, width: 2),
            ),
          ),
        );
      }
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: k == _Kind.task ? Palette.card(context) : c,
          border: Border.all(color: k == _Kind.task ? c : Palette.card(context), width: 2),
        ),
      );
    }

    String inDays(String date) {
      final n = daysBetween(today, date);
      return n == 0
          ? 'hoje'
          : n == 1
          ? 'amanhã'
          : 'em $n dias';
    }

    return SectionCard(
      title: 'Até a viagem',
      trailing: Text(total == 1 ? '1 dia' : '$total dias', style: numStyle(t.titleSmall, color: muted)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              const x0 = 7.0, lineY = 14.0;
              final x1 = w - 16;
              double xOf(String date) => x0 + (x1 - x0) * (daysBetween(today, date) / total).clamp(0.0, 1.0);
              // começo de cada mês entre hoje e a ida, com rótulo quando há espaço
              final ticks = <(double, String)>[];
              final t0 = parseIso(today);
              for (var k = 1; ; k++) {
                final m = DateTime.utc(t0.year, t0.month + k, 1);
                final iso = isoDate(m);
                if (iso.compareTo(end) >= 0) break;
                ticks.add((xOf(iso), _monthNames[m.month - 1]));
              }
              final labels = <(double, String)>[];
              var lastX = x0 + 22; // não encosta no "hoje"
              for (final (x, name) in ticks) {
                if (x - lastX >= 26 && x1 - x >= 30) {
                  labels.add((x, name));
                  lastX = x;
                }
              }
              return SizedBox(
                height: 44,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: x0,
                      right: w - x1,
                      top: lineY - 1,
                      child: Container(height: 2, color: Palette.soft(context)),
                    ),
                    for (final (x, _) in ticks)
                      Positioned(
                        left: x - 0.5,
                        top: lineY + 4,
                        child: Container(width: 1, height: 5, color: muted.withValues(alpha: 0.5)),
                      ),
                    for (final (x, name) in labels)
                      Positioned(
                        left: x - 14,
                        width: 28,
                        top: lineY + 12,
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          style: t.labelSmall?.copyWith(color: muted),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      top: lineY + 12,
                      child: Text(
                        'hoje',
                        style: t.labelSmall?.copyWith(color: muted, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: lineY + 12,
                      child: Text(
                        dateBr(end).substring(0, 5),
                        style: numStyle(t.labelSmall, weight: FontWeight.w700, color: muted),
                      ),
                    ),
                    // hoje
                    Positioned(
                      left: x0 - 6,
                      top: lineY - 6,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: cs.onSurface),
                      ),
                    ),
                    // ida
                    Positioned(
                      left: x1 - 2,
                      top: lineY - 10,
                      child: Icon(Icons.flight_takeoff, size: 20, color: cs.onSurface),
                    ),
                    for (final e in events)
                      Positioned(
                        left: xOf(e.date) - 9,
                        top: lineY - 9,
                        child: Tooltip(
                          message: '${e.label} · ${dateBr(e.date)}',
                          triggerMode: TooltipTriggerMode.tap,
                          child: SizedBox(width: 18, height: 18, child: Center(child: dot(e.kind))),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          if (late.isNotEmpty)
            Text(
              late.length == 1 ? 'Atrasada: ${late.first.label} (era ${dateBr(late.first.date).substring(0, 5)})' : '${late.length} tarefas atrasadas',
              style: t.bodyMedium?.copyWith(color: Palette.loss(context), fontWeight: FontWeight.w600),
            ),
          if (next != null)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Próximo: ',
                    style: t.bodyMedium?.copyWith(color: muted),
                  ),
                  TextSpan(
                    text: next.label,
                    style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text: ' · ${inDays(next.date)} (${dateBr(next.date).substring(0, 5)})',
                    style: t.bodyMedium?.copyWith(color: muted),
                  ),
                ],
              ),
            )
          else if (events.isEmpty)
            Text('Dê prazos às tarefas do checklist para vê-las aqui.', style: t.bodySmall?.copyWith(color: muted)),
          if (events.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                for (final (k, label) in const [
                  (_Kind.task, 'a fazer'),
                  (_Kind.done, 'feita'),
                  (_Kind.late, 'atrasada'),
                  (_Kind.cancel, 'cancelamento grátis'),
                ])
                  if (events.any((e) => e.kind == k))
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        dot(k, size: 10),
                        const SizedBox(width: 5),
                        Text(label, style: t.labelSmall?.copyWith(color: muted)),
                      ],
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final AppState s;
  final Goal g;
  final TripStatus trip;
  const _PlanCard(this.s, this.g, this.trip);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    String v(double x) => discreet.value ? '${trip.view} ••••' : inCurrency(trip.toView(x), trip.view);
    final lines = trip.plan.where((l) => l.planned > 0 || l.paid > 0).toList();
    if (lines.isEmpty) return const SizedBox.shrink();
    final bought = lines.where((l) => l.paid > 0).toList();
    final diff = bought.fold(0.0, (a, l) => a + l.diff);
    return SectionCard(
      title: 'Previsto × pago',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Icon(l.paid <= 0 ? Icons.radio_button_unchecked : Icons.check_circle,
                  size: 20, color: l.paid > 0 ? Palette.gain(context) : Palette.muted(context)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.label, style: t.bodyMedium),
                  Text(l.paid > 0 ? 'previsto ${v(l.planned)}' : 'previsto ${v(l.planned)} · ainda não comprado',
                      style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(l.paid > 0 ? v(l.paid) : '—', style: numStyle(t.bodyMedium)),
                if (l.paid > 0 && l.planned > 0 && l.diff.abs() >= 1)
                  Text(
                    '${l.diff <= 0 ? '−' : '+'}${v(l.diff.abs())}',
                    style: numStyle(t.bodySmall, color: l.diff <= 0 ? Palette.gain(context) : Theme.of(context).colorScheme.error),
                  ),
              ]),
            ]),
          ),
        if (bought.isNotEmpty && diff.abs() < 1) ...[
          const SizedBox(height: 8),
          InfoBox(Icons.check, 'O orçamento já usa os valores reais do que foi comprado.', color: Palette.gain(context)),
        ] else if (bought.isNotEmpty) ...[
          const SizedBox(height: 8),
          InfoBox(
            diff <= 0 ? Icons.savings_outlined : Icons.info_outline,
            diff <= 0
                ? 'As compras saíram ${v(-diff)} abaixo do previsto. Atualizando o orçamento, a meta fica menor e a sobra não precisa ser guardada.'
                : 'As compras saíram ${v(diff)} acima do previsto. Atualizando o orçamento, a meta passa a considerar o valor real.',
            color: diff <= 0 ? Palette.gain(context) : Palette.gold(context),
            action: g.budget == null
                ? null
                : TextButton(
                    onPressed: () => _applyReal(context),
                    child: const Text('Usar os valores reais no orçamento'),
                  ),
          ),
        ],
      ]),
    );
  }

  /// Leva o que foi pago de verdade para o orçamento (passagens, hospedagem, passeios) e recalcula a meta.
  Future<void> _applyReal(BuildContext context) async {
    final b = g.budget!;
    final ps = trip.purchases;
    double sumBrl(Set<String> items) => ps.where((p) => items.contains(p.item)).fold(0.0, (a, p) => a + p.brl);
    double sumGoal(Set<String> items) => ps.where((p) => items.contains(p.item)).fold(0.0, (a, p) => a + trip.inGoal(p));
    final flights = sumBrl({'passagens', 'seguro'});
    final lodging = sumGoal({'hospedagem'});
    final tours = sumGoal({'passeios'});
    final nb = b.copyWith(
      flightsBrl: flights > 0 ? flights : null,
      lodging: lodging > 0 && b.nights > 0 ? lodging / b.nights : null,
      tours: tours > 0 ? tours / (b.days * b.people) : null,
    );
    final total = nb.total(trip.rate <= 0 ? 1 : trip.rate);
    final err = await s.run((api) => api.saveGoal(
          id: g.id,
          name: g.name,
          icon: g.icon,
          targetCents: (total.ceil() * 100),
          deadline: g.deadline,
          couple: g.isCouple,
          currency: g.currency,
          budget: nb.toJson(),
          tripDate: g.tripDate,
        ));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Orçamento atualizado: meta de ${inCurrency(total.ceilToDouble(), g.currency)}.')));
    }
  }
}

/// Quem pagou o quê por fora, e o acerto para ficar meio a meio.
class _WhoPaidCard extends StatelessWidget {
  final AppState s;
  final Goal g;
  final TripStatus trip;
  const _WhoPaidCard(this.s, this.g, this.trip);
  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    final by = trip.paidByPerson;
    final st = trip.settlement;
    return SectionCard(
      title: 'Quem pagou',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < d.people.length; i++)
          if ((by[d.people[i].id] ?? 0) > 0 || d.people.length <= 2)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                PersonAvatar(d.people[i].name, Palette.person(context, i)),
                const SizedBox(width: 12),
                Expanded(child: Text('${cap(d.people[i].name)}, do próprio bolso', style: t.bodyMedium)),
                Text(money(by[d.people[i].id] ?? 0), style: numStyle(t.bodyMedium)),
              ]),
            ),
        if (trip.fromFundBrl > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              CircleAvatar(radius: 18, backgroundColor: Palette.soft(context), child: const Icon(Icons.savings_outlined, size: 18)),
              const SizedBox(width: 12),
              Expanded(child: Text('Do fundo do casal', style: t.bodyMedium)),
              Text(money(trip.fromFundBrl), style: numStyle(t.bodyMedium)),
            ]),
          ),
        if (st != null) ...[
          const SizedBox(height: 8),
          InfoBox(
            Icons.balance,
            'Para ficar meio a meio: ${cap(d.person(st.$1).name)} passa ${money(st.$3)} para ${cap(d.person(st.$2).name)}, '
            'ou aporta esse valor a mais no fundo.',
            color: Palette.gold(context),
          ),
        ] else if (by.values.any((v) => v > 0)) ...[
          const SizedBox(height: 8),
          InfoBox(Icons.check, 'Vocês estão meio a meio no que foi pago por fora.', color: Palette.gain(context)),
        ],
      ]),
    );
  }
}

/* ------------------------------------------------------------ registrar compra */

/// [item] e [currency]: já escolhidos numa compra nova (ex.: moeda do plano de câmbio).
Future<void> showPurchaseEditor(BuildContext context, AppState s, Goal g, Purchase? p, {String? item, String? currency}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PurchaseEditor(s, g, p, item: item, currency: currency),
    );

class _PurchaseEditor extends StatefulWidget {
  final AppState s;
  final Goal g;
  final Purchase? p;
  final String? item, currency;
  const _PurchaseEditor(this.s, this.g, this.p, {this.item, this.currency});
  @override
  State<_PurchaseEditor> createState() => _PurchaseEditorState();
}

class _PurchaseEditorState extends State<_PurchaseEditor> {
  AppData get d => widget.s.data!;
  late String _item = widget.p?.item ?? widget.item ?? 'passagens';
  late final _desc = TextEditingController(text: widget.p?.description ?? '');
  late String _date = widget.p?.date ?? d.today;
  late String _currency = widget.p?.currency ?? widget.currency ?? 'BRL';
  late final _value = TextEditingController(text: widget.p == null ? '' : _num(widget.p!.value));
  late final _brl = TextEditingController(text: widget.p == null ? '' : _num(widget.p!.brl));
  late bool _fromFund = widget.p?.fromFund ?? false;
  late int _paidBy = widget.p?.paidBy ?? d.me.id;
  late int _installments = widget.p?.installments ?? 1;
  late String _first = widget.p?.firstInstallment ?? _nextMonth(d.today);
  late String? _cancel = widget.p?.cancelUntil;
  bool _brlTouched = false;
  bool _busy = false;
  String? _error;

  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll('.', ',');
  static double _val(TextEditingController c) => (parseCents(c.text) ?? 0) / 100;
  static String _nextMonth(String today) {
    final y = int.parse(today.substring(0, 4)), m = int.parse(today.substring(5, 7));
    return m == 12 ? '${y + 1}-01' : '$y-${(m + 1).toString().padLeft(2, '0')}';
  }

  bool get _isCash => _item == 'moeda';

  /// Moedas oferecidas: real e a moeda da meta (e, na moeda comprada, as da viagem).
  List<String> get _currencies {
    final goalCur = widget.g.currency;
    if (_isCash) return [for (final c in currencies) c.code];
    return {'BRL', goalCur, if (widget.p != null) widget.p!.currency}.toList();
  }

  /// Preenche "quanto saiu em reais" pela cotação de hoje, até a pessoa digitar o valor real.
  void _syncBrl() {
    if (_currency == 'BRL' || _brlTouched) return;
    final r = widget.s.rate(_currency);
    final v = _val(_value);
    _brl.text = r == null || v <= 0 ? '' : (v * r).toStringAsFixed(2).replaceAll('.', ',');
  }

  int get _brlCents => _currency == 'BRL' ? (parseCents(_value.text) ?? 0) : (parseCents(_brl.text) ?? 0);

  /// Saques do fundo: divididos pela parte de cada um (ou só do dono, na meta individual).
  List<(int, int)> get _split {
    final total = _brlCents;
    if (total <= 0) return const [];
    if (!widget.g.isCouple) return [(widget.g.personId ?? d.me.id, total)];
    final fund = widget.s.portfolio!.fund();
    final people = d.people.where((x) => fund.pct(x.id) > 0).toList();
    if (people.isEmpty) return [(d.me.id, total)];
    final out = <(int, int)>[];
    var left = total;
    for (var i = 0; i < people.length; i++) {
      final c = i == people.length - 1 ? left : (total * fund.pct(people[i].id)).round();
      out.add((people[i].id, c));
      left -= c;
    }
    return out;
  }

  Future<void> _pickDate({required bool cancel}) async {
    final now = parseIso(d.today);
    final initial = parseIso(cancel ? (_cancel ?? d.today) : _date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: cancel ? now : DateTime.utc(now.year - 2),
      lastDate: cancel ? DateTime.utc(now.year + 3) : now,
    );
    if (picked == null) return;
    setState(() => cancel ? _cancel = isoDate(picked) : _date = isoDate(picked));
  }

  Future<void> _save() async {
    final value = _val(_value);
    final brl = _brlCents;
    final desc = _desc.text.trim().isEmpty ? purchaseItems[_item]! : _desc.text.trim();
    if (value <= 0 || brl <= 0) {
      setState(() => _error = _currency == 'BRL' ? 'Informe o valor.' : 'Informe o valor e quanto saiu em reais.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'meta_id': widget.g.id,
      'item': _item,
      'descricao': desc,
      'data': _date,
      'moeda': _currency,
      'valor': value,
      'valor_brl_centavos': brl,
      'origem': _fromFund ? 'fundo' : 'fora',
      if (!_fromFund) 'pago_por': _paidBy,
      if (!_fromFund) 'parcelas': _installments,
      if (!_fromFund && _installments > 1) 'primeira_parcela': _first,
      'cancelar_ate': _cancel,
      if (_fromFund) 'saques': [for (final (pid, c) in _split) {'pessoa_id': pid, 'valor_centavos': c}],
    };
    final err = await widget.s.run((api) => api.savePurchase(widget.p?.id, body));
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

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Apagar compra?'),
        content: Text(widget.p!.fromFund ? 'O valor volta para o fundo do casal.' : 'A compra sai da viagem.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Apagar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final p = widget.p!;
    int? undo;
    final err = await widget.s.run((api) async => undo = await api.deletePurchase(p.id));
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
    } else {
      Navigator.pop(context);
      showUndo(messenger, widget.s, p.fromFund ? 'Compra apagada. O valor voltou para o fundo.' : 'Compra apagada', undo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    if (!_currencies.contains(_currency)) _currency = _currencies.first;
    final prefix = _currency == 'BRL' ? 'R\$ ' : '$_currency ';
    final split = _split;
    final months = [for (var i = 0; i < 13; i++) _addMonth(_nextMonth(d.today), i - 1)];
    if (!months.contains(_first)) months.insert(0, _first);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.p == null ? 'Registrar compra' : 'Editar compra', style: t.headlineSmall),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in purchaseItems.entries)
                ChoiceChip(
                  avatar: Icon(_itemIcons[e.key], size: 18),
                  label: Text(e.value),
                  selected: _item == e.key,
                  onSelected: (_) => setState(() {
                    _item = e.key;
                    if (_isCash && _currency == 'BRL') _currency = currencyOf(widget.g.currency) != null && widget.g.currency != 'BRL' ? widget.g.currency : 'USD';
                    _syncBrl();
                  }),
                ),
            ]),
            const SizedBox(height: 16),
            TextField(
              controller: _desc,
              maxLength: 60,
              decoration: InputDecoration(labelText: 'Descrição', hintText: _isCash ? 'Ex.: pesos na Wise' : 'Ex.: voo LATAM, hotel em Santiago'),
            ),
            Row(children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _value,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: _isCash ? 'Quanto recebeu' : 'Valor', prefixText: prefix),
                  onChanged: (_) => setState(_syncBrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('moeda-$_currency-$_item'),
                  initialValue: _currency,
                  decoration: const InputDecoration(labelText: 'Moeda'),
                  items: [for (final c in _currencies) DropdownMenuItem(value: c, child: Text('${currencyOf(c)?.flag ?? ''} $c'))],
                  onChanged: (v) => setState(() {
                    _currency = v!;
                    _brlTouched = false;
                    _syncBrl();
                  }),
                ),
              ),
            ]),
            if (_currency != 'BRL') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _brl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Quanto saiu em reais', prefixText: 'R\$ ', helperText: 'Com taxa e IOF, como aparece na fatura ou na Wise'),
                onChanged: (_) => setState(() => _brlTouched = true),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _pickDate(cancel: false),
              icon: const Icon(Icons.event_outlined),
              label: Text('Comprado em ${dateBr(_date)}'),
            ),
            const SizedBox(height: 16),
            Text('De onde saiu o dinheiro', style: t.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, icon: Icon(Icons.savings_outlined), label: Text('Do fundo')),
                ButtonSegment(value: false, icon: Icon(Icons.credit_card), label: Text('Cartão / outra conta')),
              ],
              selected: {_fromFund},
              onSelectionChanged: (v) => setState(() => _fromFund = v.first),
            ),
            const SizedBox(height: 8),
            if (_fromFund)
              InfoBox(
                Icons.info_outline,
                split.isEmpty
                    ? 'O valor sai do fundo, dividido pela parte de cada um.'
                    : 'Sai ${money(_brlCents / 100)} do fundo: ${split.map((x) => '${money(x.$2 / 100)} de ${cap(d.person(x.$1).name)}').join(' e ')}, pela parte de cada um.',
              )
            else ...[
              Text('Quem pagou', style: t.labelLarge),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (var i = 0; i < d.people.length; i++)
                  // surpresa: quem paga é quem a prepara
                  if (!widget.g.secret || d.people[i].id == d.me.id)
                  ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: Palette.person(context, i), child: Text(d.people[i].name.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 11))),
                    label: Text(cap(d.people[i].name)),
                    selected: _paidBy == d.people[i].id,
                    onSelected: (_) => setState(() => _paidBy = d.people[i].id),
                  ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _installments,
                    decoration: const InputDecoration(labelText: 'Parcelas'),
                    items: [for (var n = 1; n <= 24; n++) DropdownMenuItem(value: n, child: Text(n == 1 ? 'À vista' : '${n}x'))],
                    onChanged: (v) => setState(() => _installments = v!),
                  ),
                ),
                if (_installments > 1) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _first,
                      decoration: const InputDecoration(labelText: '1ª parcela'),
                      items: [for (final m in months) DropdownMenuItem(value: m, child: Text(deadlineBr(m)))],
                      onChanged: (v) => setState(() => _first = v!),
                    ),
                  ),
                ],
              ]),
              if (_installments > 1 && _brlCents > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('$_installments x ${money(_brlCents / 100 / _installments)}', style: t.bodySmall?.copyWith(color: muted)),
                ),
            ],
            if (!_isCash) ...[
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(cancel: true),
                    icon: const Icon(Icons.event_busy_outlined),
                    label: Text(_cancel == null ? 'Cancelamento grátis até… (opcional)' : 'Cancelamento grátis até ${dateBr(_cancel!)}'),
                  ),
                ),
                if (_cancel != null) IconButton(tooltip: 'Tirar prazo', onPressed: () => setState(() => _cancel = null), icon: const Icon(Icons.close)),
              ]),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Salvando…' : 'Salvar')),
            if (widget.p != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                onPressed: _busy ? null : _delete,
                child: const Text('Apagar compra'),
              ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
        ),
      ),
    );
  }

  static String _addMonth(String ym, int n) {
    final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7)) - 1 + n;
    final yy = y + (m >= 0 ? m ~/ 12 : (m - 11) ~/ 12);
    return '${yy.toString().padLeft(4, '0')}-${(((m % 12) + 12) % 12 + 1).toString().padLeft(2, '0')}';
  }
}
