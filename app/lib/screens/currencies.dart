import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';
import '../currency.dart';
import '../destination.dart';
import '../format.dart';
import '../model.dart';
import '../help.dart';
import '../native.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

const _prefsKey = 'alerta_moedas';

/// Aba Moedas: cotação de agora, comparação com a média de 1 ano e aviso para comprar.
class CurrenciesPage extends StatefulWidget {
  final AppState s;
  const CurrenciesPage(this.s, {super.key});
  @override
  State<CurrenciesPage> createState() => _CurrenciesPageState();
}

class _CurrenciesPageState extends State<CurrenciesPage> with WidgetsBindingObserver {
  Quotes? _q;
  String? _error;
  bool _loading = false;
  Set<String> _watch = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SharedPreferences.getInstance().then((p) => setState(() => _watch = (p.getStringList(_prefsKey) ?? const []).toSet()));
    _load();
    // "tempo real": renova a cada minuto enquanto a aba está aberta
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.resumed) _load(quiet: true);
  }

  Future<void> _load({bool quiet = false}) async {
    if (_loading) return;
    if (!quiet) setState(() => _loading = true);
    try {
      final q = await widget.s.api.quotes();
      unawaited(saveOfflineRates({for (final x in q.list) x.code: x.value}, q.updatedAt)); // para o conversor sem internet
      if (mounted) {
        setState(() {
          _q = q;
          _error = null;
        });
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(String code) async {
    final next = {..._watch};
    next.contains(code) ? next.remove(code) : next.add(code);
    setState(() => _watch = next);
    (await SharedPreferences.getInstance()).setStringList(_prefsKey, next.toList());
    final allowed = await Native.setCurrencyAlerts(next.toList());
    if (!mounted) return;
    final name = currencyOf(code)?.name ?? code;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !allowed && next.contains(code)
              ? 'Para receber o aviso, permita as notificações do Fundo do Casal nos ajustes do celular.'
              : next.contains(code)
              ? 'Combinado: aviso quando o $name ficar abaixo da média de 1 ano.'
              : 'Aviso do $name desligado.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _q;
    final t = Theme.of(context).textTheme;
    if (q == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _load, child: const Text('Tentar de novo')),
                  ],
                ),
              ),
      );
    }
    // moedas que perdem valor rápido (inflação alta) ficam fora: abaixo da média é tendência, não oportunidade
    for (final x in q.list) {
      if (x.yearVsUsd != null) yearChangeVsUsd[x.code] = x.yearVsUsd!;
    }
    final below = q.list.where((x) => x.belowAverage && !isUnstable(x.code)).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 104),
        children: [
          _OpportunityCard(below),
          for (final x in q.list) _QuoteCard(x, watched: _watch.contains(x.code), onBell: () => _toggle(x.code), paid: _paidAvg(x.code)),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(
              'Atualizado às ${DateFormat.Hm('pt_BR').format(q.updatedAt)} · renova a cada minuto · fonte: AwesomeAPI. '
              'É a cotação comercial; na Wise ou no cartão o valor final sai um pouco maior por causa da taxa e do IOF.',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(color: Palette.muted(context)),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Sem conexão agora: mostrando a última cotação.', textAlign: TextAlign.center, style: t.bodySmall),
            ),
        ],
      ),
    );
  }
}

/// Resumo no topo: quais moedas estão abaixo da média de 1 ano.
class _OpportunityCard extends StatelessWidget {
  final List<Quote> below;
  const _OpportunityCard(this.below);
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final soft = Colors.white.withValues(alpha: 0.75);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(colors: [Color(0xFF1C3354), Color(0xFF2F6B8F)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('BOM MOMENTO PARA COMPRAR?', style: t.labelLarge?.copyWith(color: soft, letterSpacing: 0.3)),
                ),
                HelpButton(Topic.cotacoes, color: soft),
              ],
            ),
            const SizedBox(height: 4),
            if (below.isEmpty)
              Text('Nenhuma moeda está abaixo da média do último ano agora.', style: t.titleMedium?.copyWith(color: Colors.white))
            else ...[
              Text(
                below.length == 1 ? '1 moeda abaixo da média de 1 ano' : '${below.length} moedas abaixo da média de 1 ano',
                style: t.titleLarge?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final x in below)
                    Pill(
                      '${x.info.flag}  ${x.code}  ${(x.vsAvg! * 100).toStringAsFixed(1).replaceAll('.', ',')}%',
                      color: Colors.white,
                      background: Colors.white.withValues(alpha: 0.16),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Text('Toque no sino de uma moeda para receber um aviso quando ela ficar abaixo da média.', style: t.bodySmall?.copyWith(color: soft)),
          ],
        ),
      ),
    );
  }
}

extension on State<CurrenciesPage> {
  /// Preço médio pago nas compras de moeda das viagens (reais por unidade). null se ainda não comprou.
  double? _paidAvg(String code) {
    var amount = 0.0, brl = 0.0;
    for (final p in widget.s.data?.purchases ?? const <Purchase>[]) {
      if (p.item != 'moeda' || p.currency != code || p.value <= 0) continue;
      amount += p.value;
      brl += p.brl;
    }
    return amount <= 0 ? null : brl / amount;
  }
}

class _QuoteCard extends StatelessWidget {
  final Quote q;
  final bool watched;
  final VoidCallback onBell;
  /// Preço médio pago nas compras desta moeda (reais por unidade), se já comprou.
  final double? paid;
  const _QuoteCard(this.q, {required this.watched, required this.onBell, this.paid});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final info = q.info;
    final vs = q.vsAvg;
    final good = Palette.gain(context);
    final up = q.change >= 0;
    // valor principal: "US$ 1 = R$ 5,69" ou, nas moedas pequenas, "R$ 1 = 180,05 CLP"
    final main = info.small
        ? 'R\$ 1 = ${NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: 2).format(1 / q.value)} ${q.code}'
        : '1 ${q.code} = R\$ ${rateText(q.value)}';
    final secondary = info.small ? '1 ${q.code} = R\$ ${rateText(q.value)}' : 'R\$ 100 = ${inCurrency(100 / q.value, q.code)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(info.flag, style: const TextStyle(fontSize: 30)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(info.name, style: t.titleMedium),
                        Text('${info.country} · ${q.code}', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: watched ? 'Desligar aviso' : 'Avisar quando ficar abaixo da média',
                    onPressed: onBell,
                    icon: Icon(watched ? Icons.notifications_active : Icons.notifications_none, color: watched ? Palette.gold(context) : null),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(main, style: numStyle(t.titleLarge)),
                          ),
                          Text(
                            secondary,
                            style: numStyle(t.bodySmall, weight: FontWeight.w400, color: Palette.muted(context)),
                          ),
                        ],
                      ),
                    ),
                    Pill(
                      '${up ? '+' : ''}${q.change.toStringAsFixed(2).replaceAll('.', ',')}% hoje',
                      icon: up ? Icons.arrow_upward : Icons.arrow_downward,
                      color: Palette.muted(context),
                    ),
                  ],
                ),
              ),
              if (q.history.length >= 5) ...[const SizedBox(height: 12), Padding(padding: const EdgeInsets.only(right: 8), child: _Spark(q, paid: paid))],
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: vs == null
                    ? const SizedBox.shrink()
                    : isUnstable(info.code)
                    ? InfoBox(
                        Icons.info_outline,
                        '${_pctAbs(vs)} ${vs < 0 ? 'abaixo' : 'acima'} da média de 1 ano. ${unstableReason(info.code)}, '
                        'então o app planeja as viagens para lá em dólar e não conta esta moeda como oportunidade.',
                        color: Palette.muted(context),
                      )
                    : InfoBox(
                        vs < 0 ? Icons.thumb_up_alt_outlined : Icons.schedule,
                        vs < 0
                            ? '${_pctAbs(vs)} abaixo da média de 1 ano (R\$ ${rateText(q.avg365!)}). Bom momento para comprar.'
                            : '${_pctAbs(vs)} acima da média de 1 ano (R\$ ${rateText(q.avg365!)}). Vale esperar, se der.',
                        color: vs < 0 ? good : Palette.muted(context),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _pctAbs(double v) => '${(v.abs() * 100).toStringAsFixed(1).replaceAll('.', ',')}%';
}

/// Gráfico pequeno dos últimos 90 dias, com a média de 1 ano tracejada.
class _Spark extends StatelessWidget {
  final Quote q;
  final double? paid;
  const _Spark(this.q, {this.paid});
  @override
  Widget build(BuildContext context) {
    final h = q.history;
    final values = [for (final e in h) e.$2, ?q.avg365, ?paid];
    final lo = values.reduce((a, b) => a < b ? a : b), hi = values.reduce((a, b) => a > b ? a : b);
    final pad = (hi - lo) * 0.15 + hi * 0.001;
    final color = q.belowAverage ? Palette.gain(context) : Theme.of(context).colorScheme.primary;
    final label = Theme.of(context).textTheme.labelSmall?.copyWith(color: Palette.muted(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 64,
          child: LineChart(
            LineChartData(
              minY: lo - pad,
              maxY: hi + pad,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: const FlTitlesData(show: false),
              lineTouchData: const LineTouchData(enabled: false),
              extraLinesData: q.avg365 == null && paid == null
                  ? null
                  : ExtraLinesData(
                      horizontalLines: [
                        if (q.avg365 != null)
                          HorizontalLine(y: q.avg365!, color: Palette.muted(context).withValues(alpha: 0.7), strokeWidth: 1, dashArray: const [4, 4]),
                        if (paid != null) HorizontalLine(y: paid!, color: Palette.gold(context), strokeWidth: 1.5, dashArray: const [2, 3]),
                      ],
                    ),
              lineBarsData: [
                LineChartBarData(
                  spots: [for (var i = 0; i < h.length; i++) FlSpot(i.toDouble(), h[i].$2)],
                  isCurved: true,
                  preventCurveOverShooting: true,
                  color: color,
                  barWidth: 2,
                  dotData: FlDotData(checkToShowDot: (s, _) => s.x == h.length - 1),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0.0)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text('Últimos 90 dias · tracejado = média de 1 ano', style: label),
        if (paid != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(children: [
              for (var k = 0; k < 3; k++)
                Container(width: 3, height: 3, margin: const EdgeInsets.only(right: 2), decoration: BoxDecoration(color: Palette.gold(context), shape: BoxShape.circle)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  discreet.value ? 'pontilhado = o preço médio que vocês pagaram' : 'pontilhado = vocês pagaram em média R\$ ${rateText(paid!)}',
                  style: label,
                ),
              ),
            ]),
          ),
      ],
    );
  }
}
