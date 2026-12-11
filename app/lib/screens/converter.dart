// Conversor de bolso: quanto é em reais (e o contrário), com a última cotação guardada no celular.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../currency.dart';
import '../destination.dart';
import '../state.dart';
import '../theme.dart';

const _lastKey = 'conversor_moeda';

/// Abre o conversor. Funciona sem internet (e até sem os dados do app) com a última cotação guardada.
Future<void> showConverter(BuildContext context, AppState s, {String? currency}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _Converter(s, currency),
    );

class _Converter extends StatefulWidget {
  final AppState s;
  final String? currency;
  const _Converter(this.s, this.currency);
  @override
  State<_Converter> createState() => _ConverterState();
}

class _ConverterState extends State<_Converter> {
  final _foreign = TextEditingController();
  final _brl = TextEditingController();
  String _code = 'USD';
  String? _trip; // moeda da próxima viagem (vem primeiro na lista)
  Map<String, double> _rates = const {};
  DateTime? _at;
  bool _fresh = false; // cotação buscada agora (senão: a guardada no celular)
  bool _typedBrl = false; // a pessoa digitou em reais
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _foreign.dispose();
    _brl.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final d = widget.s.data;
    final copy = await OfflineCopy.load();
    final last = (await SharedPreferences.getInstance()).getString(_lastKey);
    final trip = d == null ? copy?.currency : (switch (nextTrip(d)) { final g? => localCurrency(g), null => null });
    final code = widget.currency ?? last ?? trip ?? 'USD';
    if (!mounted) return;
    setState(() {
      _trip = trip;
      _code = code != 'BRL' && currencyOf(code) != null ? code : 'USD';
      // a cópia guardada é sempre a mais recente das duas (o app guarda a cada vez que carrega)
      _rates = (copy?.rates.isNotEmpty ?? false) ? copy!.rates : (d?.rates ?? const {});
      _at = (copy?.rates.isNotEmpty ?? false) ? copy!.ratesAt : d?.ratesAt;
      _ready = true;
    });
    // a cotação de agora, se houver internet
    try {
      final q = await widget.s.api.quotes();
      final rates = {for (final x in q.list) x.code: x.value};
      await saveOfflineRates(rates, q.updatedAt);
      if (!mounted) return;
      setState(() {
        _rates = rates;
        _at = q.updatedAt;
        _fresh = true;
      });
      _recalc();
    } catch (_) {/* sem internet: fica com a guardada */}
  }

  int _decimals(String code) => code == 'BRL' ? 2 : ((currencyOf(code)?.small ?? false) ? 0 : 2);

  void _recalc() {
    final r = _rates[_code];
    if (r == null || r <= 0) return;
    if (_typedBrl) {
      final v = parseTyped(_brl.text);
      _foreign.text = v == null ? '' : numberBr(v / r, _decimals(_code));
    } else {
      final v = parseTyped(_foreign.text);
      _brl.text = v == null ? '' : numberBr(v * r, 2);
    }
  }

  Future<void> _pick(String code) async {
    setState(() => _code = code);
    _recalc();
    (await SharedPreferences.getInstance()).setString(_lastKey, code);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    final info = currencyOf(_code)!;
    final r = _rates[_code];
    final codes = [?_trip, ...currencies.map((c) => c.code).where((c) => c != _trip)];
    final symbol = switch (_code) { 'USD' => 'US\$', 'EUR' => '€', _ => _code };
    final hm = DateFormat("dd/MM 'às' HH:mm", 'pt_BR');
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Conversor', style: t.headlineSmall),
            const SizedBox(height: 4),
            Text('Digite o preço em ${info.name.toLowerCase()} ou em reais.', style: t.bodyMedium?.copyWith(color: muted)),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final c in codes)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('${currencyOf(c)!.flag} $c'),
                      selected: c == _code,
                      onSelected: (_) => _pick(c),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _foreign,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: numStyle(t.titleLarge),
              decoration: InputDecoration(labelText: '${info.name} ($_code)', prefixText: '$symbol '),
              onChanged: (_) {
                _typedBrl = false;
                _recalc();
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Icon(Icons.swap_vert, color: muted),
            ),
            TextField(
              controller: _brl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: numStyle(t.titleLarge),
              decoration: const InputDecoration(labelText: 'Reais (R\$)', prefixText: 'R\$ '),
              onChanged: (_) {
                _typedBrl = true;
                _recalc();
              },
            ),
            if (banknotes[_code] case final notes?) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Notas:', style: t.bodySmall?.copyWith(color: muted)),
                for (final n in notes)
                  ActionChip(
                    label: Text(numberBr(n.toDouble(), 0)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      _foreign.text = numberBr(n.toDouble(), 0);
                      _typedBrl = false;
                      _recalc();
                    },
                  ),
              ]),
            ],
            const SizedBox(height: 16),
            if (!_ready)
              const LinearProgressIndicator()
            else if (r == null || r <= 0)
              Text('Ainda não há cotação guardada no celular. Abra o app uma vez com internet.', style: t.bodySmall?.copyWith(color: Palette.warn(context)))
            else ...[
              Text(
                info.small ? 'R\$ 1 = ${numberBr(1 / r, 0)} $_code · $_code 1.000 = ${money2(1000 * r)}' : '1 $_code = ${money2(r)} · R\$ 1 = ${numberBr(1 / r, 2)} $_code',
                style: numStyle(t.bodyMedium, weight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  _fresh ? 'Cotação de agora' : 'Sem internet: cotação guardada${_at == null ? '' : ' em ${hm.format(_at!.toLocal())}'}',
                  'é a comercial; casa de câmbio, Wise e cartão cobram um pouco mais.',
                ].join(' · '),
                style: t.bodySmall?.copyWith(color: muted),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Reais sempre com o valor (o conversor não mostra dinheiro de vocês, então ignora o modo discreto).
String money2(double v) => NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: v < 0.1 ? 4 : 2).format(v);
