import 'package:material_ui/material_ui.dart';

import '../currency.dart';
import '../format.dart';
import '../seen.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import '../year_review.dart';
import 'summary_sheet.dart';

void openYearReview(BuildContext context, AppState s, [int? year]) {
  final y = year ?? revealedReviewYear(s.data!.today);
  seen.openedReview(y);
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => YearReviewPage(s, y)));
}

/// Atalho na tela do casal, de 15 de dezembro (quando a retrospectiva do ano é liberada) até o fim de janeiro.
class YearReviewTile extends StatelessWidget {
  final AppState s;
  const YearReviewTile(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!;
    final month = d.today.substring(5, 7);
    final year = reviewTileYear(d);
    if (year == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Material(
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(colors: [Palette.couple.first, Palette.couple.last])),
          child: InkWell(
            onTap: () => openYearReview(context, s, year),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.auto_awesome, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text('Retrospectiva $year', style: t.titleMedium?.copyWith(color: Colors.white))),
                      if (seen.newReview(year)) const NewBadge(),
                    ]),
                    Text(month == '12' ? 'O ano do casal em números (parcial até o dia 31)' : 'O ano do casal em números',
                        style: t.bodySmall?.copyWith(color: Colors.white70)),
                  ]),
                ),
                const Icon(Icons.chevron_right, color: Colors.white),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class YearReviewPage extends StatefulWidget {
  final AppState s;
  final int year;
  const YearReviewPage(this.s, this.year, {super.key});
  @override
  State<YearReviewPage> createState() => _YearReviewPageState();
}

class _YearReviewPageState extends State<YearReviewPage> {
  AppState get s => widget.s;
  late int _year = widget.year;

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
    if (d == null || s.portfolio == null || s.investments == null) return Scaffold(appBar: AppBar());
    final years = reviewYears(d);
    final t = Theme.of(context).textTheme;
    if (!years.contains(_year)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Retrospectiva')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: InfoBox(Icons.auto_awesome_outlined, 'A retrospectiva de $_year fica pronta em 15 de dezembro de $_year.'),
        ),
      );
    }
    final r = yearReview(s, _year);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Retrospectiva'),
        actions: [
          IconButton(
            tooltip: 'Ano anterior',
            onPressed: years.isNotEmpty && _year > years.first ? () => setState(() => _year--) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Text('$_year', style: numStyle(t.titleMedium)),
          IconButton(
            tooltip: 'Próximo ano',
            onPressed: years.isNotEmpty && _year < years.last ? () => setState(() => _year++) : null,
            icon: const Icon(Icons.chevron_right),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(padding: const EdgeInsets.only(top: 4, bottom: 32), children: [
        _hero(context, r),
        if (r.isEmpty)
          SectionCard(child: Text('Nenhum registro em $_year.', style: t.bodyMedium))
        else ...[
          if (r.contributed > 0) _people(context, r),
          if (r.contributed > 0 && r.monthsElapsed > 0) _constancy(context, r),
          _working(context, r),
          if (r.goals.isNotEmpty) _goals(context, r),
          if (r.purchases.isNotEmpty) _trip(context, r),
          if (r.hasOther) _other(context, r),
          if (r.milestones.isNotEmpty)
            SectionCard(
              title: 'Marcos do ano',
              trailing: Text('${r.milestones.length}', style: numStyle(t.titleMedium, color: Palette.gold(context))),
              child: Wrap(spacing: 8, runSpacing: 8, children: [for (final m in r.milestones) MilestoneBadge(m)]),
            ),
          if (r.forecasts.isNotEmpty) _forecast(context, r),
        ],
      ]),
    );
  }

  Widget _hero(BuildContext context, YearReview r) {
    final t = Theme.of(context).textTheme;
    final two = s.data!.people.length > 1;
    Widget stat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: t.bodySmall?.copyWith(color: Colors.white70)),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: numStyle(t.titleMedium, color: Colors.white))),
        ]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(colors: Palette.couple, begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('RETROSPECTIVA ${r.year}', style: t.labelLarge?.copyWith(color: Colors.white70, letterSpacing: 0.4)),
          if (r.partial) Text('Parcial: até ${dateBr(r.endDate)}', style: t.bodySmall?.copyWith(color: Colors.white70)),
          const SizedBox(height: 14),
          Text(
            r.hasFund ? (two ? 'Guardaram juntos' : 'Guardado no ano') : (r.partial ? 'Patrimônio hoje' : 'Patrimônio em 31/12'),
            style: t.bodyMedium?.copyWith(color: Colors.white70),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(money(r.hasFund ? r.contributed : r.end.gross + r.otherEnd.gross),
                style: numStyle(t.displaySmall, weight: FontWeight.w800, color: Colors.white)),
          ),
          const SizedBox(height: 16),
          Row(children: [
            if (r.hasFund) ...[
              Expanded(child: stat('O fundo rendeu', money(r.earnings))),
              Expanded(child: stat(r.partial ? 'Fundo hoje' : 'Fundo em 31/12', money(r.end.gross))),
              Expanded(child: stat('Meses com aporte', '${r.monthsWithAporte} de ${r.monthsElapsed}')),
            ] else ...[
              Expanded(child: stat('Investimentos renderam', money(r.otherEarnings))),
              Expanded(child: stat(r.otherFlow >= 0 ? 'Aplicado no ano' : 'Resgatado no ano', money(r.otherFlow.abs()))),
            ],
          ]),
        ]),
      ),
    );
  }

  Widget _people(BuildContext context, YearReview r) {
    final d = s.data!;
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Quem guardou',
      child: Column(children: [
        for (var i = 0; i < d.people.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PersonAvatar(d.people[i].name, Palette.person(context, i), size: 30),
                const SizedBox(width: 10),
                Expanded(child: Text(cap(d.people[i].name), style: t.bodyLarge)),
                Text(money(r.byPerson[d.people[i].id] ?? 0), style: numStyle(t.bodyLarge)),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: r.contributed <= 0 ? 0 : (r.byPerson[d.people[i].id] ?? 0) / r.contributed,
                  minHeight: 8,
                  color: Palette.person(context, i),
                  backgroundColor: Palette.soft(context),
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _line(BuildContext context, IconData icon, String text, {Color? color}) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: color ?? Palette.muted(context)),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: t.bodyMedium)),
      ]),
    );
  }

  Widget _constancy(BuildContext context, YearReview r) {
    final d = s.data!;
    final two = d.people.length > 1;
    final gold = Palette.gold(context);
    return SectionCard(
      title: 'Constância',
      child: Column(children: [
        if (r.bestStreak > 0)
          _line(context, Icons.local_fire_department,
              'Maior sequência: ${r.bestStreak} ${r.bestStreak == 1 ? 'mês' : 'meses seguidos'}${two ? ' com os dois aportando' : ' com aporte'}.',
              color: gold),
        if (two && r.monthsBoth > 0)
          _line(context, Icons.people_outline, 'Os dois aportaram em ${r.monthsBoth} de ${r.monthsElapsed} ${r.monthsElapsed == 1 ? 'mês' : 'meses'}.'),
        if (r.bestMonth != null) _line(context, Icons.emoji_events_outlined, 'Mês mais forte: ${monthName('${r.bestMonth}-01')}, com ${money(r.bestMonthValue)}.'),
        if (r.biggest != null)
          _line(context, Icons.trending_up,
              'Maior aporte: ${money(r.biggest!.amount)}${two ? ', de ${cap(d.person(r.biggest!.personId).name)}' : ''}, em ${dateBr(r.biggest!.date)}.'),
        if (r.avgMonthly > 0) _line(context, Icons.calendar_month_outlined, 'Média de ${money(r.avgMonthly)} por mês.'),
      ]),
    );
  }

  Widget _working(BuildContext context, YearReview r) {
    final gain = Palette.gain(context);
    return SectionCard(
      title: 'O dinheiro trabalhando',
      child: Column(children: [
        if (r.hasFund) _line(context, Icons.savings_outlined, 'O fundo rendeu ${money(r.earnings)} sem ninguém precisar fazer nada.', color: gain),
        if (r.selicYear > 0)
          _line(context, Icons.show_chart,
              'A Selic rendeu ${pct(r.selicYear)}${r.partial ? ' até agora' : ' no ano'}: R\$ 1.000 aplicados em 1º de janeiro viraram ${money(1000 * (1 + r.selicYear), always: true)}.'),
        if (r.inflation != null)
          _line(
            context,
            Icons.local_grocery_store_outlined,
            'A inflação (IPCA) foi ${pct(r.inflation!.ipca)} de janeiro a ${monthName('${r.inflation!.to}-01')}: '
            '${r.inflation!.real >= 0 ? 'o fundo rendeu ${pct(r.inflation!.real)} acima dela' : 'o fundo ficou ${pct(-r.inflation!.real)} abaixo dela'}, antes do imposto.',
            color: r.inflation!.real >= 0 ? gain : null,
          ),
        if (r.withdrawn > 0)
          _line(context, Icons.outbox_outlined,
              'Saiu do fundo: ${money(r.withdrawn)}${r.tripSpent >= r.withdrawn - 0.005 ? ', tudo para a viagem' : r.tripSpent > 0 ? ', sendo ${money(r.tripSpent)} para a viagem' : ''}.'),
      ]),
    );
  }

  Widget _goals(BuildContext context, YearReview r) {
    final t = Theme.of(context).textTheme;
    final gain = Palette.gain(context);
    return SectionCard(
      title: 'Metas',
      child: Column(children: [
        for (final g in r.goals)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(g.goal.name, style: t.bodyLarge)),
                Text((g.end - g.start).abs() < 0.0005 ? pct(g.end) : '${pct(g.start)} → ${pct(g.end)}',
                    style: numStyle(t.bodyMedium, color: g.end > g.start ? gain : null)),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Stack(children: [
                  LinearProgressIndicator(value: g.end, minHeight: 8, color: gain.withValues(alpha: 0.45), backgroundColor: Palette.soft(context)),
                  LinearProgressIndicator(value: g.start, minHeight: 8, color: gain, backgroundColor: Colors.transparent),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _trip(BuildContext context, YearReview r) {
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Viagem',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _line(context, Icons.shopping_bag_outlined,
            '${r.purchases.length} ${r.purchases.length == 1 ? 'compra registrada' : 'compras registradas'}, ${money(r.purchasesBrl)} no total.'),
        for (final c in r.cash)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              SizedBox(width: 20, child: Text(currencyOf(c.currency)?.flag ?? '', style: const TextStyle(fontSize: 16))),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${discreet.value ? '${c.currency} ••••' : inCurrency(c.amount, c.currency)} trocados · preço médio R\$ ${rateText(c.avgRate)}',
                  style: t.bodyMedium,
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _other(BuildContext context, YearReview r) {
    final earn = r.otherEarnings;
    return SectionCard(
      title: 'Outros investimentos',
      child: Column(children: [
        _line(context, Icons.account_balance_outlined, '${money(r.otherStart.gross)} → ${money(r.otherEnd.gross)} ${r.partial ? 'até agora' : 'no ano'}.'),
        if (earn.abs() >= 0.01)
          _line(context, earn >= 0 ? Icons.trending_up : Icons.trending_down, '${earn >= 0 ? 'Renderam' : 'Variaram'} ${money(earn)} além do que foi aplicado.',
              color: earn >= 0 ? Palette.gain(context) : Palette.loss(context)),
        _line(context, Icons.summarize_outlined, 'Patrimônio ${r.partial ? 'hoje' : 'em 31/12'}: ${money(r.end.gross + r.otherEnd.gross)} (fundo + outros).'),
      ]),
    );
  }

  Widget _forecast(BuildContext context, YearReview r) {
    final t = Theme.of(context).textTheme;
    final today = s.data!.today;
    return SectionCard(
      title: 'Daqui para frente',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('No ritmo de ${r.year}${r.avgMonthly > 0 ? ' (média de ${money(r.avgMonthly)} por mês)' : ''}, com a Selic de hoje:',
            style: t.bodySmall?.copyWith(color: Palette.muted(context))),
        const SizedBox(height: 4),
        for (final f in r.forecasts)
          _line(
            context,
            f.months == null ? Icons.hourglass_empty : Icons.flag_outlined,
            f.months == null
                ? '${f.goal.name}: nesse ritmo não chega. Vale aumentar o aporte.'
                : f.months == 0
                    ? '${f.goal.name}: chega este mês.'
                    : '${f.goal.name}: chega em ${deadlineBr(monthsFromToday(today, f.months!))}'
                        '${f.goal.deadline != null && monthsFromToday(today, f.months!).compareTo(f.goal.deadline!) > 0 ? ' (depois do prazo, ${deadlineBr(f.goal.deadline!)})' : ''}.',
          ),
      ]),
    );
  }
}
